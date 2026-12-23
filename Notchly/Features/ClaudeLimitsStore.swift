import Foundation

/// 화면에 보여 주는 Claude 요금제 한도.
enum ClaudeLimit: String {
    case fiveHour, fable, sevenDay

    var title: String {
        switch self {
        case .fiveHour: "5시간"
        case .fable: "Fable"
        case .sevenDay: "주간"
        }
    }

    /// 며칠 단위로 리셋되는 한도인지(Fable 한도도 주간이다).
    var isWeekly: Bool { self != .fiveHour }
}

/// Claude 요금제의 5시간·Fable·주간 한도 사용률. 두 곳에서 받아 합친다.
/// - 상태 표시줄 스크립트(scripts/claude-statusline.sh)가 남기는 파일: 터미널에서 응답을 받을 때마다 갱신된다. Fable은 없다.
/// - Claude Code 조회(ClaudeUsageFetcher): 요금제의 한도가 모두 들어 있다. 타일이 보일 때만 조회한다.
@MainActor
@Observable
final class ClaudeLimitsStore {
    struct Window: Equatable {
        var usedPercent: Double
        var resetsAt: Date?
        /// 이 값을 받은 시각.
        var measuredAt: Date

        /// 리셋 시각이 지났으면 지금 사용량은 알 수 없다(새 창에서 이미 썼을 수 있음). 그럴 때는 nil.
        func current(at now: Date) -> Window? {
            if let resetsAt, now >= resetsAt { return nil }
            return self
        }

        func isExpired(at now: Date) -> Bool {
            resetsAt.map { now >= $0 } ?? false
        }
    }

    /// 한 번에 받은 한도 값.
    struct Snapshot {
        var updatedAt: Date
        var windows: [ClaudeLimit: Window] = [:]
        /// 요금제의 한도가 모두 들어 있는지. 상태 표시줄은 리셋이 지난 한도를 빼고 넘기므로,
        /// 거기에 없다고 해서 요금제에 없는 한도라고 볼 수는 없다.
        var isComplete: Bool
        /// Fable 한도가 있는지 없는지 응답으로 알 수 있었는지.
        var knowsFable = false
    }

    enum Status: Equatable {
        case notConnected
        case ready
    }

    private var statusLine: Snapshot?
    private var usage: Snapshot?

    var status: Status { statusLine == nil && usage == nil ? .notConnected : .ready }

    /// 가장 최근에 받은 값. 요금제에 없는 한도면 nil.
    func window(_ limit: ClaudeLimit) -> Window? {
        let newestFirst = [statusLine, usage].compactMap { $0 }.sorted { $0.updatedAt > $1.updatedAt }
        for snapshot in newestFirst {
            if let window = snapshot.windows[limit] { return window }
            if snapshot.isComplete { return nil }
        }
        return nil
    }

    /// 홈 타일 첫 줄에 보여 줄 한도. 고른 한도가 요금제에 없으면 다른 쪽을 대신 보여 준다.
    func homeLimit(preferred: ClaudeLimit) -> ClaudeLimit {
        let other: ClaudeLimit = preferred == .fable ? .fiveHour : .fable
        return window(preferred) == nil && window(other) != nil ? other : preferred
    }

    /// 보여 주는 한도 가운데 가장 오래된 값의 시각.
    func updatedAt(of limits: [ClaudeLimit]) -> Date? {
        limits.compactMap { window($0)?.measuredAt }.min()
            ?? [statusLine, usage].compactMap { $0?.updatedAt }.max()
    }

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastModified: Date?
    @ObservationIgnored private var isFetching = false
    @ObservationIgnored private var nextFetch = Date.distantPast

    static nonisolated var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notchly/claude-limits.json")
    }

    func start(settings: AppSettings) {
        reload()
        timer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
        if settings.isTileVisible(.claude) {
            Task { await refreshUsage() }
        }
    }

    func reload() {
        let url = Self.fileURL
        guard let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else {
            statusLine = nil
            lastModified = nil
            return
        }
        guard modified != lastModified else { return }
        lastModified = modified

        guard let data = try? Data(contentsOf: url),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let limits = object["rate_limits"] as? [String: Any] else { return }
        let updatedAt = (object["updated_at"] as? Double).map { Date(timeIntervalSince1970: $0) } ?? modified
        statusLine = Snapshot(statusLine: limits, at: updatedAt)
    }

    /// Claude Code에 사용량을 물어본다. CLI를 실행하는 일이라 5분(실패하면 1분)에 한 번만 한다.
    func refreshUsage() async {
        guard !isFetching, Date.now >= nextFetch else { return }
        isFetching = true
        let result = await ClaudeUsageFetcher.fetch()
        isFetching = false
        nextFetch = .now.addingTimeInterval(result == nil ? 60 : 300)
        if let result { apply(usage: result) }
    }

    func apply(usage new: Snapshot) {
        var new = new
        // Fable 한도를 알 수 없는 응답이면 마지막으로 알던 값을 유지한다.
        if !new.knowsFable { new.windows[.fable] = usage?.windows[.fable] }
        usage = new
    }
}

// MARK: - 응답 해석

extension ClaudeLimitsStore.Snapshot {
    /// 상태 표시줄 JSON의 rate_limits. 예: {"seven_day": {"used_percentage": 8, "resets_at": 1798171200}}
    init(statusLine limits: [String: Any], at date: Date) {
        func window(_ key: String) -> ClaudeLimitsStore.Window? {
            guard let dict = limits[key] as? [String: Any],
                  let used = (dict["used_percentage"] as? NSNumber)?.doubleValue else { return nil }
            let reset = (dict["resets_at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
            return ClaudeLimitsStore.Window(usedPercent: used, resetsAt: reset, measuredAt: date)
        }
        self.init(updatedAt: date, isComplete: false)
        windows[.fiveHour] = window("five_hour")
        windows[.sevenDay] = window("seven_day")
    }

    /// Claude Code 조회 응답의 rate_limits. 요금제에 없는 한도는 null이고, 모델별 주간 한도는 model_scoped 배열에 있다.
    init(usage limits: [String: Any], at date: Date) {
        func window(_ value: Any?) -> ClaudeLimitsStore.Window? {
            guard let dict = value as? [String: Any],
                  let used = (dict["utilization"] as? NSNumber)?.doubleValue else { return nil }
            return ClaudeLimitsStore.Window(usedPercent: used, resetsAt: Self.date(dict["resets_at"]), measuredAt: date)
        }
        self.init(updatedAt: date, isComplete: true)
        windows[.fiveHour] = window(limits["five_hour"])
        windows[.sevenDay] = window(limits["seven_day"])
        if let models = limits["model_scoped"] as? [[String: Any]] {
            knowsFable = true
            windows[.fable] = window(models.first {
                ($0["display_name"] as? String)?.localizedCaseInsensitiveContains("fable") ?? false
            })
        }
    }

    /// "2026-12-25T04:00:00+00:00". 소수 초가 붙어 오기도 해서 떼고 읽는다.
    private static func date(_ value: Any?) -> Date? {
        guard let text = value as? String else { return nil }
        return ISO8601DateFormatter().date(from: text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression))
    }
}
