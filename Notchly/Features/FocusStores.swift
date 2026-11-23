import AppKit

/// 여러 개를 동시에 돌릴 수 있는 타이머.
/// 왼쪽에서 시간을 맞춘 뒤 시작하면 목록에 하나씩 추가된다.
@MainActor
@Observable
final class TimersStore {
    struct RunningTimer: Identifiable, Equatable {
        let id = UUID()
        var label: String
        var total: TimeInterval
        /// 진행 중이면 끝나는 시각, 멈춰 있으면 nil.
        var endDate: Date?
        /// 멈췄을 때 남은 시간.
        var pausedRemaining: TimeInterval

        var isRunning: Bool { endDate != nil }

        func remaining(at now: Date) -> TimeInterval {
            endDate.map { max(0, $0.timeIntervalSince(now)) } ?? pausedRemaining
        }

        func progress(at now: Date) -> Double {
            total > 0 ? 1 - remaining(at: now) / total : 0
        }
    }

    static let maxSeconds: TimeInterval = 10 * 3600
    static let sounds = ["Glass", "Hero", "Ping", "Submarine", "Funk", "Blow", "Bottle", "Frog", "Morse", "Pop", "Purr", "Sosumi", "Tink", "Basso"]

    /// 새로 시작할 타이머 시간.
    private(set) var draft: TimeInterval = 25 * 60
    private(set) var timers: [RunningTimer] = []
    /// 화면 갱신용 현재 시각(진행 중일 때 0.25초마다 바뀜).
    private(set) var now = Date()

    @ObservationIgnored var onFinish: ((String) -> Void)?
    @ObservationIgnored private var ticker: Timer?
    @ObservationIgnored private weak var settings: AppSettings?
    @ObservationIgnored private var counter = 0

    func start(settings: AppSettings) {
        self.settings = settings
    }

    var isRunning: Bool { timers.contains(where: \.isRunning) }

    /// 가장 먼저 끝나는 진행 중 타이머.
    var soonest: RunningTimer? {
        timers.filter(\.isRunning).min { $0.remaining(at: now) < $1.remaining(at: now) }
    }

    // MARK: 새 타이머 시간

    func setDraft(seconds: TimeInterval) {
        draft = min(max(seconds.rounded(), 1), Self.maxSeconds)
    }

    func adjustDraft(by seconds: TimeInterval) {
        setDraft(seconds: draft + seconds)
    }

    // MARK: 타이머 목록

    func startDraft() {
        counter += 1
        let label = Self.format(draft) + " 타이머"
        timers.append(RunningTimer(label: label, total: draft, endDate: Date().addingTimeInterval(draft), pausedRemaining: draft))
        now = Date()
        ensureTicker()
    }

    func toggle(_ id: RunningTimer.ID) {
        guard let index = timers.firstIndex(where: { $0.id == id }) else { return }
        let current = Date()
        if timers[index].isRunning {
            timers[index].pausedRemaining = timers[index].remaining(at: current)
            timers[index].endDate = nil
        } else {
            timers[index].endDate = current.addingTimeInterval(timers[index].pausedRemaining)
        }
        now = current
        ensureTicker()
    }

    func remove(_ id: RunningTimer.ID) {
        timers.removeAll { $0.id == id }
        ensureTicker()
    }

    private func ensureTicker() {
        if isRunning, ticker == nil {
            ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        } else if !isRunning {
            ticker?.invalidate()
            ticker = nil
        }
    }

    private func tick() {
        now = Date()
        let finished = timers.filter { $0.isRunning && $0.remaining(at: now) <= 0 }
        guard !finished.isEmpty else { return }
        timers.removeAll { timer in finished.contains { $0.id == timer.id } }
        ensureTicker()
        playAlarm()
        for timer in finished { onFinish?(timer.label) }
    }

    /// 설정에서 고른 소리를 정한 횟수만큼 울린다.
    func playAlarm(sound: String? = nil, repeats: Int? = nil) {
        let name = sound ?? settings?.alarmSound ?? "Glass"
        let count = max(1, repeats ?? settings?.alarmRepeat ?? 3)
        guard let first = NSSound(named: name) else { return }
        let gap = max(first.duration, 0.4) + 0.15
        for index in 0..<count {
            DispatchQueue.main.asyncAfter(deadline: .now() + gap * Double(index)) {
                (NSSound(named: name)?.copy() as? NSSound)?.play()
            }
        }
    }

    // MARK: 형식

    static func format(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// "7:30", "45"(분), "1:15:00" 같은 입력을 초로 바꾼다.
    static func parse(_ text: String) -> TimeInterval? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":").map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        let values = parts.compactMap { $0 }
        let seconds: Int
        switch values.count {
        case 1: seconds = values[0] * 60
        case 2: seconds = values[0] * 60 + values[1]
        case 3: seconds = values[0] * 3600 + values[1] * 60 + values[2]
        default: return nil
        }
        return seconds > 0 ? TimeInterval(seconds) : nil
    }
}

/// 간단한 할 일 목록.
@MainActor
@Observable
final class TodoStore {
    struct Item: Identifiable, Codable, Equatable {
        var id = UUID()
        var title: String
        var isDone = false
    }

    private(set) var items: [Item] = []
    private let defaultsKey = "todos"

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let saved = try? JSONDecoder().decode([Item].self, from: data) {
            items = saved
        }
    }

    func add(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        items.append(Item(title: trimmed))
        save()
    }

    func toggle(_ item: Item) {
        guard let index = items.firstIndex(of: item) else { return }
        items[index].isDone.toggle()
        save()
    }

    func remove(_ item: Item) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clearDone() {
        items.removeAll(where: \.isDone)
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}
