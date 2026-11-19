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

    func set(minutes: Int) {
        stopTicker()
        isRunning = false
        total = TimeInterval(minutes * 60)
        remaining = total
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
