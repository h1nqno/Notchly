import AppKit

/// 맥북을 덮어도 잠들지 않고 하던 작업이 계속 돌게 한다.
/// 평소 덮었을 때 화면이 꺼지는 건 맥이 잠들기 때문이라, 잠자기를 막는 동안에는 화면도 직접 꺼야 한다.
///
/// 잠자기는 세 가지를 겹쳐 쓴다.
/// 1. 가만히 둘 때의 잠자기: ProcessInfo 활동(앱이 끝나면 macOS가 알아서 푼다).
/// 2. 덮개를 닫을 때의 잠자기: 덮개 스위치. 권한이 필요 없지만 powerd가 지울 수 있다.
/// 3. 모든 잠자기: `pmset disablesleep`. 관리자 권한을 한 번 허용했을 때만 쓴다.
@MainActor
@Observable
final class KeepAwakeStore {
    /// 배터리로 쓰는 중 이 값 이하가 되면 끈다.
    static let batteryFloor = 20

    enum Notice: Equatable {
        case lowBattery
        /// 전체 잠자기를 되돌리지 못함. 그대로 두면 맥이 잠들지 않는다.
        case restoreFailed
    }

    /// 덮었다가 열었을 때 보여 주는 결과.
    struct LidReport: Equatable {
        var closedFor: TimeInterval
        var slept: TimeInterval
        /// 시계 오차를 빼고 1초 이상 잠든 적이 없으면 끊기지 않은 것으로 본다.
        var isUninterrupted: Bool { slept < 1 }
    }

    private(set) var startedAt: Date?
    /// 전체 잠자기까지 막고 있는지(3번).
    private(set) var isReinforced = false
    /// 켜 둔 동안 실제로 잠들었던 시간. 0이면 끊기지 않았다는 뜻이다.
    private(set) var sleptSeconds: TimeInterval = 0
    private(set) var lastReport: LidReport?
    private(set) var notice: Notice?
    private(set) var isAuthorizing = false
    private(set) var isPermissionGranted = SystemSleep.Permission.isGranted

    var isActive: Bool { startedAt != nil }

    @ObservationIgnored var onLidReport: ((LidReport) -> Void)?
    @ObservationIgnored private var lidClosed: (at: Date, sleepClock: TimeInterval)?
    @ObservationIgnored private weak var power: PowerMonitor?
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watchdog: Process?
    @ObservationIgnored private var sleepClockAtStart: TimeInterval = 0
    @ObservationIgnored private let defaults = UserDefaults.standard

    private static let activeKey = "keepAwake.active"
    private static let askedKey = "keepAwake.askedPermission"

    /// 앱을 켤 때 부른다. 항상 꺼진 상태로 시작하고, 켜 둔 채 비정상 종료됐다면 시스템 값을 되돌린다.
    func prepare(power: PowerMonitor) {
        self.power = power
        if defaults.bool(forKey: Self.activeKey) { restoreSystem() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        SystemSleep.observeLid { [weak self] in
            MainActor.assumeIsolated { self?.updateLid() }
        }
    }

    // MARK: - 켜고 끄기

    func start() {
        guard !isActive else { return }
        notice = nil
        guard !isBatteryLow else {
            notice = .lowBattery
            return
        }
        // 도중에 죽어도 다음 실행에서 되돌릴 수 있도록 먼저 기록한다.
        defaults.set(true, forKey: Self.activeKey)
        startedAt = .now
        sleptSeconds = 0
        lastReport = nil
        lidClosed = nil
        sleepClockAtStart = Self.sleepClock
        // 자동 잠자기를 막고, 화면이 꺼져도 아래 타이머가 늦춰지지 않게 한다(App Nap 방지).
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiated, reason: "Notchly: keep running with lid closed")
        SystemSleep.setLidSleepDisabled(true)
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }

        isPermissionGranted = SystemSleep.Permission.isGranted
        if isPermissionGranted {
            reinforce()
        } else if !defaults.bool(forKey: Self.askedKey) {
            // 암호 창은 처음 한 번만 저절로 띄운다. 취소했다면 카드의 버튼으로 다시 열 수 있다.
            defaults.set(true, forKey: Self.askedKey)
            Task { await requestPermission() }
        }
    }

    func stop() {
        guard isActive else { return }
        timer?.invalidate()
        timer = nil
        startedAt = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        restoreSystem()
    }

    func requestPermission() async {
        guard !isAuthorizing else { return }
        isAuthorizing = true
        await SystemSleep.Permission.grant()
        isAuthorizing = false
        isPermissionGranted = SystemSleep.Permission.isGranted
        if isPermissionGranted && isActive { reinforce() }
    }

    func removePermission() async {
        guard !isAuthorizing else { return }
        stop()
        isAuthorizing = true
        await SystemSleep.Permission.revoke()
        isAuthorizing = false
        isPermissionGranted = SystemSleep.Permission.isGranted
        guard !isPermissionGranted else { return }
        defaults.set(false, forKey: Self.askedKey)
        // 권한을 제거하면서 전체 잠자기도 되돌렸으므로 남은 실패 알림과 감시 프로세스를 정리한다.
        restoreSystem()
    }

    // MARK: - 유지

    /// 5초마다, 그리고 충전기를 꽂거나 뺄 때와 잠에서 깰 때 부른다.
    func check() {
        guard isActive else { return }
        sleptSeconds = max(0, Self.sleepClock - sleepClockAtStart)
        if isBatteryLow {
            stop()
            // 되돌리지 못했다는 알림이 더 급하다.
            if notice == nil { notice = .lowBattery }
            sleepIfLidClosed()
            return
        }
        SystemSleep.setLidSleepDisabled(true)
        if isReinforced && !SystemSleep.isAllSleepDisabled { reinforce() }
        updateLid()
    }

    /// 덮인 채로 꺼졌으면 직접 재운다. 전체 잠자기 해제가 커널에 늦게 반영되면
    /// 덮개 스위치를 되돌려도 잠들지 않고 배터리가 바닥날 때까지 켜져 있을 수 있다.
    private func sleepIfLidClosed() {
        Task {
            try? await Task.sleep(for: .seconds(2))
            guard !isActive, SystemSleep.isLidClosed, !SystemSleep.hasExternalDisplay else { return }
            SystemSleep.sleepNow()
        }
    }

    /// 덮개를 여닫을 때와 5초마다 부른다. 덮은 뒤에 화면이 다시 켜졌으면 또 끈다.
    /// 덮개를 열면 화면은 macOS가 켠다.
    private func updateLid() {
        guard isActive else { return }
        let closed = SystemSleep.isLidClosed
        recordLid(closed: closed)
        if closed { SystemSleep.turnOffBuiltInDisplay() }
    }

    /// 덮은 시각을 기억했다가 열면 결과를 알린다.
    func recordLid(closed: Bool) {
        if closed {
            if lidClosed == nil { lidClosed = (.now, Self.sleepClock) }
        } else if let start = lidClosed {
            lidClosed = nil
            let report = LidReport(closedFor: Date.now.timeIntervalSince(start.at), slept: max(0, Self.sleepClock - start.sleepClock))
            lastReport = report
            onLidReport?(report)
        }
    }

    private func reinforce() {
        isReinforced = SystemSleep.setAllSleepDisabled(true)
        if isReinforced && watchdog?.isRunning != true { watchdog = SystemSleep.startWatchdog() }
    }

    private func restoreSystem() {
        let needsReset = isReinforced || (isPermissionGranted && SystemSleep.isAllSleepDisabled)
        let restored = !needsReset || SystemSleep.setAllSleepDisabled(false)
        SystemSleep.setLidSleepDisabled(false)
        isReinforced = false
        notice = restored ? nil : .restoreFailed
        if restored {
            watchdog?.terminate()
            watchdog = nil
            defaults.set(false, forKey: Self.activeKey)
        }
    }

    private var isBatteryLow: Bool {
        guard let power, let level = power.level, !power.isPluggedIn else { return false }
        return level <= Self.batteryFloor
    }

    /// 부팅 뒤 지금까지 잠들어 있던 시간. 앞의 시계는 자는 동안에도 가고 뒤의 시계는 멈춘다.
    private static var sleepClock: TimeInterval {
        let total = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        let awake = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        return total > awake ? TimeInterval(total - awake) / 1_000_000_000 : 0
    }
}
