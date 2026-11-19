import AppKit

/// Apple Music / Spotify의 재생 정보를 받아 오고 제어한다.
/// 두 앱이 보내는 분산 알림으로 변화를 감지하고, 세부 정보와 제어는 AppleScript로 처리한다.
@MainActor
@Observable
final class MediaController {
    struct Track: Equatable {
        var title: String
        var artist: String
        var album: String
        var duration: Double
        var sourceName: String
    }

    enum Player: String, CaseIterable {
        case music = "com.apple.Music"
        case spotify = "com.spotify.client"

        var displayName: String { self == .music ? "Apple Music" : "Spotify" }
        var notificationName: String {
            self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged"
        }
        var isRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty }
    }

    enum Source: Equatable {
        case app(Player)
    }

    /// 한 소스에서 읽은 상태.
    struct Snapshot {
        var source: Source
        var playing: Bool
        var title: String
        var artist: String
        var album: String
        var duration: Double
        var position: Double
    }

    private(set) var track: Track?
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    private(set) var source: Source?

    @ObservationIgnored private var position: Double = 0
    @ObservationIgnored private var positionDate = Date()
    @ObservationIgnored private var artworkKey: String?
    @ObservationIgnored private let scriptQueue = DispatchQueue(label: "notchly.applescript")
    @ObservationIgnored private var refreshTimer: Timer?
    @ObservationIgnored private var isRefreshing = false

    func start() {
        let center = DistributedNotificationCenter.default()
        for player in Player.allCases {
            center.addObserver(forName: Notification.Name(player.notificationName), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        // 앱을 껐다 켰을 때 등 알림이 없는 변화를 보정한다.
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        refresh()
    }

    func elapsed(at date: Date) -> Double {
        guard let track else { return 0 }
        let value = isPlaying ? position + date.timeIntervalSince(positionDate) : position
        return min(max(value, 0), track.duration > 0 ? track.duration : value)
    }

    // MARK: - 제어

    func togglePlayPause() { send(.toggle) }
    func next() { send(.next) }
    func previous() { send(.previous) }

    private enum Command { case toggle, next, previous }

    private func send(_ command: Command) {
        guard let source else { return }
        // 반응이 바로 보이도록 재생 상태를 먼저 바꿔 둔다.
        if command == .toggle {
            position = elapsed(at: Date())
            positionDate = Date()
            isPlaying.toggle()
        }
        scriptQueue.async { [weak self] in
            switch source {
            case let .app(player):
                let verb = switch command {
                case .toggle: "playpause"
                case .next: "next track"
                case .previous: "previous track"
                }
                _ = Self.run("tell application id \"\(player.rawValue)\" to \(verb)")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    // MARK: - 상태 읽기

    func refresh() {
        guard !isRefreshing else { return }
        let players = Player.allCases.filter(\.isRunning)
        guard !players.isEmpty else {
            clear()
            return
        }
        isRefreshing = true
        scriptQueue.async { [weak self] in
            let snapshots = players.compactMap(Self.readApp)
            // 재생 중인 앱을 우선하고, 없으면 일시정지 상태라도 곡이 있는 앱을 쓴다.
            let chosen = snapshots.first(where: \.playing) ?? snapshots.first
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.isRefreshing = false
                    if let chosen { self.apply(chosen) } else { self.clear() }
                }
            }
        }
    }

    private func clear() {
        track = nil
        isPlaying = false
        artwork = nil
        artworkKey = nil
        source = nil
    }

    private func apply(_ snapshot: Snapshot) {
        guard !snapshot.title.isEmpty else { clear(); return }
        source = snapshot.source
        let sourceName: String
        switch snapshot.source {
        case let .app(player): sourceName = player.displayName
        }
        let newTrack = Track(title: snapshot.title, artist: snapshot.artist, album: snapshot.album, duration: snapshot.duration, sourceName: sourceName)
        track = newTrack
        isPlaying = snapshot.playing
        position = snapshot.position
        positionDate = Date()

        let key = "\(sourceName)|\(newTrack.title)|\(newTrack.album)"
        if key != artworkKey {
            artworkKey = key
            artwork = nil
            loadArtwork(snapshot, key: key)
        }
    }

    private func loadArtwork(_ snapshot: Snapshot, key: String) {
        let deliver: @Sendable (NSImage?) -> Void = { [weak self] image in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if self?.artworkKey == key { self?.artwork = image }
                }
            }
        }
        if case .app(.music) = snapshot.source {
            scriptQueue.async {
                let data = Self.run("tell application id \"com.apple.Music\" to get raw data of artwork 1 of current track")?.data
                deliver(data.flatMap(NSImage.init(data:)))
            }
            return
        }
        scriptQueue.async {
            let urlString = Self.run("tell application id \"com.spotify.client\" to get artwork url of current track")?.stringValue
            Self.download(urlString, deliver)
        }
    }

    nonisolated private static func download(_ urlString: String?, _ deliver: @escaping @Sendable (NSImage?) -> Void) {
        guard let urlString, let url = URL(string: urlString), url.scheme?.hasPrefix("http") == true else { return }
        URLSession.shared.dataTask(with: url) { data, _, _ in
            deliver(data.flatMap(NSImage.init(data:)))
        }.resume()
    }

    // MARK: - AppleScript

    nonisolated private static func readApp(_ player: Player) -> Snapshot? {
        let source = """
        tell application id "\(player.rawValue)"
            if player state is stopped then return {"stopped", "", "", "", "0", "0"}
            set s to player state as string
            set t to current track
            return {s, name of t as string, artist of t as string, album of t as string, (duration of t) as string, (player position) as string}
        end tell
        """
        guard let descriptor = run(source), descriptor.numberOfItems >= 6 else { return nil }
        let v = (1...6).map { descriptor.atIndex($0)?.stringValue ?? "" }
        guard !v[1].isEmpty else { return nil }
        // 숫자 항목은 소수점이 쉼표인 로캘에 대비한다.
        func number(_ s: String) -> Double { Double(s.replacingOccurrences(of: ",", with: ".")) ?? 0 }
        var duration = number(v[4])
        if player == .spotify { duration /= 1000 } // Spotify는 밀리초
        return Snapshot(source: .app(player), playing: v[0] == "playing", title: v[1], artist: v[2], album: v[3],
                        duration: duration, position: number(v[5]))
    }

    nonisolated private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil ? result : nil
    }
}
