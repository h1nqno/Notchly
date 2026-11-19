import Foundation

/// Claude 요금제의 5시간·주간 한도 사용률.
/// Claude Code 상태 표시줄 스크립트(scripts/claude-statusline.sh)가 남기는 파일을 읽는다.
/// 값은 Claude Code가 응답을 받을 때마다 갱신되므로, 쓰지 않는 동안에는 마지막 값이 유지된다.
@MainActor
@Observable
final class ClaudeLimitsStore {
    struct Window: Equatable {
        var usedPercent: Double
        var resetsAt: Date?

        /// 리셋 시각이 지났으면 새 창이 시작된 것이므로 0%로 본다.
        func current(at now: Date) -> Window {
            if let resetsAt, now >= resetsAt { return Window(usedPercent: 0, resetsAt: nil) }
            return self
        }

        var remainingPercent: Double { max(0, 100 - usedPercent) }
    }

    enum Status: Equatable {
        case notConnected
        case ready
    }

    private(set) var status: Status = .notConnected
    private(set) var fiveHour: Window?
    private(set) var sevenDay: Window?
    private(set) var updatedAt: Date?

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastModified: Date?

    static var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notchly/claude-limits.json")
    }

    func start() {
        reload()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }

    func reload() {
        let url = Self.fileURL
        guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else {
            status = .notConnected
            return
        }
        guard modified != lastModified else { return }
        lastModified = modified

        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let limits = object["rate_limits"] as? [String: Any] else { return }
        fiveHour = Self.window(limits["five_hour"])
        sevenDay = Self.window(limits["seven_day"])
        if let seconds = object["updated_at"] as? Double {
            updatedAt = Date(timeIntervalSince1970: seconds)
        }
        status = .ready
    }

    private static func window(_ value: Any?) -> Window? {
        guard let dict = value as? [String: Any],
              let used = (dict["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
        let reset = (dict["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        return Window(usedPercent: used, resetsAt: reset)
    }
}
