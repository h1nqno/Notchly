import AppKit

/// 포모도로·사용자 지정 타이머.
@MainActor
@Observable
final class FocusTimer {
    private(set) var total: TimeInterval = 25 * 60
    private(set) var remaining: TimeInterval = 25 * 60
    private(set) var isRunning = false

    @ObservationIgnored var onFinish: (() -> Void)?
    @ObservationIgnored private var endDate: Date?
    @ObservationIgnored private var ticker: Timer?

    var progress: Double { total > 0 ? 1 - remaining / total : 0 }

    var remainingText: String {
        let s = Int(remaining.rounded(.up))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    static let maxSeconds: TimeInterval = 10 * 3600

    func set(minutes: Int) { set(seconds: TimeInterval(minutes * 60)) }

    /// 1초 ~ 10시간 사이로 시간을 정한다(멈춘 상태에서만).
    func set(seconds: TimeInterval) {
        guard !isRunning else { return }
        stopTicker()
        total = min(max(seconds.rounded(), 1), Self.maxSeconds)
        remaining = total
    }

    func adjust(by seconds: TimeInterval) {
        set(seconds: total + seconds)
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

    func toggle() {
        isRunning ? pause() : resume()
    }

    func resume() {
        guard remaining > 0 else { return }
        endDate = Date().addingTimeInterval(remaining)
        isRunning = true
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    func pause() {
        tick()
        stopTicker()
        isRunning = false
    }

    func reset() {
        stopTicker()
        isRunning = false
        remaining = total
    }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining <= 0 {
            stopTicker()
            isRunning = false
            remaining = total
            NSSound(named: "Glass")?.play()
            onFinish?()
        }
    }

    private func stopTicker() {
        ticker?.invalidate()
        ticker = nil
        endDate = nil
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
