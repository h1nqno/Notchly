import AppKit

/// Apple Music / Spotify의 재생 정보를 받아 오고 제어한다.
/// 두 앱이 보내는 분산 알림으로 변화를 감지하고, 세부 정보와 제어는 AppleScript로 처리한다.
/// (브라우저 재생 등 다른 앱은 지원하지 않는다.)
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

        var appName: String { self == .music ? "Music" : "Spotify" }
        var displayName: String { self == .music ? "Apple Music" : "Spotify" }
        var notificationName: String {
            self == .music ? "com.apple.Music.playerInfo" : "com.spotify.client.PlaybackStateChanged"
        }
        var isRunning: Bool {
            !NSRunningApplication.runningApplications(withBundleIdentifier: rawValue).isEmpty
        }
    }

    private(set) var track: Track?
    private(set) var isPlaying = false
    private(set) var artwork: NSImage?
    private(set) var activePlayer: Player?

    @ObservationIgnored private var position: Double = 0
    @ObservationIgnored private var positionDate = Date()
    @ObservationIgnored private var artworkKey: String?
    @ObservationIgnored private let scriptQueue = DispatchQueue(label: "notchly.applescript")
    @ObservationIgnored private var refreshTimer: Timer?

    func start() {
        let center = DistributedNotificationCenter.default()
        for player in Player.allCases {
            center.addObserver(forName: Notification.Name(player.notificationName), object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.activePlayer = player
                    self?.refresh()
                }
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

    func togglePlayPause() { command("playpause") }
    func next() { command("next track") }
    func previous() { command("previous track") }

    private func command(_ verb: String) {
        guard let player = currentPlayer() else { return }
        let source = "tell application id \"\(player.rawValue)\" to \(verb)"
        scriptQueue.async { [weak self] in
            _ = Self.run(source)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
    }

    // MARK: - 상태 읽기

    /// 재생 중인 앱을 우선하고, 없으면 마지막으로 알림을 보낸 앱을 쓴다.
    private func currentPlayer() -> Player? {
        if let activePlayer, activePlayer.isRunning { return activePlayer }
        return Player.allCases.first { $0.isRunning }
    }

    func refresh() {
        let running = Player.allCases.filter(\.isRunning)
        guard !running.isEmpty else {
            clear()
            return
        }
        scriptQueue.async { [weak self] in
            // 재생 중인 앱을 찾는다. 없으면 일시정지 상태라도 곡이 있는 앱을 쓴다.
            var states: [(Player, [String])] = []
            for player in running {
                if let info = Self.readState(player) { states.append((player, info)) }
            }
            let chosen = states.first { $0.1[0] == "playing" } ?? states.first
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self else { return }
                    guard let chosen else { self.clear(); return }
                    self.apply(player: chosen.0, info: chosen.1)
                }
            }
        }
    }

    private func clear() {
        track = nil
        isPlaying = false
        artwork = nil
        artworkKey = nil
    }

    private func apply(player: Player, info: [String]) {
        // info: state, title, artist, album, duration(sec), position(sec)
        guard info.count >= 6, !info[1].isEmpty else { clear(); return }
        activePlayer = player
        var duration = Double(info[4]) ?? 0
        if player == .spotify { duration /= 1000 } // Spotify는 밀리초
        let newTrack = Track(title: info[1], artist: info[2], album: info[3], duration: duration, sourceName: player.displayName)
        track = newTrack
        isPlaying = info[0] == "playing"
        position = Double(info[5]) ?? 0
        positionDate = Date()

        let key = "\(player.rawValue)|\(newTrack.title)|\(newTrack.album)"
        if key != artworkKey {
            artworkKey = key
            artwork = nil
            loadArtwork(player: player, key: key)
        }
    }

    private func loadArtwork(player: Player, key: String) {
        scriptQueue.async { [weak self] in
            switch player {
            case .music:
                let data = Self.run("tell application id \"com.apple.Music\" to get raw data of artwork 1 of current track")?.data
                let image = data.flatMap(NSImage.init(data:))
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if self?.artworkKey == key { self?.artwork = image }
                    }
                }
            case .spotify:
                guard let urlString = Self.run("tell application id \"com.spotify.client\" to get artwork url of current track")?.stringValue,
                      let url = URL(string: urlString) else { return }
                URLSession.shared.dataTask(with: url) { data, _, _ in
                    let image = data.flatMap(NSImage.init(data:))
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            if self?.artworkKey == key { self?.artwork = image }
                        }
                    }
                }.resume()
            }
        }
    }

    // MARK: - AppleScript

    nonisolated private static func readState(_ player: Player) -> [String]? {
        let source = """
        tell application id "\(player.rawValue)"
            if player state is stopped then return {"stopped", "", "", "", "0", "0"}
            set s to player state as string
            set t to current track
            return {s, name of t as string, artist of t as string, album of t as string, (duration of t) as string, (player position) as string}
        end tell
        """
        guard let descriptor = run(source), descriptor.numberOfItems >= 6 else { return nil }
        let values = (1...6).map { descriptor.atIndex($0)?.stringValue ?? "" }
        // 숫자 항목(길이·위치)은 소수점이 쉼표인 로캘에 대비한다.
        return values.enumerated().map { index, value in
            index >= 4 ? value.replacingOccurrences(of: ",", with: ".") : value
        }
    }

    nonisolated private static func run(_ source: String) -> NSAppleEventDescriptor? {
        var error: NSDictionary?
        let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil ? result : nil
    }
}
