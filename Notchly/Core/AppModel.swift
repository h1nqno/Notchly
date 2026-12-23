import SwiftUI

enum NotchState: Equatable {
    case closed
    case open
}

enum NotchTab: String, CaseIterable, Identifiable {
    case home, media, tray, clipboard, focus, shortcuts
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "홈"
        case .media: "미디어"
        case .tray: "트레이"
        case .clipboard: "클립보드"
        case .focus: "집중"
        case .shortcuts: "단축어"
        }
    }

    var symbol: String {
        switch self {
        case .home: "gauge.with.dots.needle.67percent"
        case .media: "play.circle.fill"
        case .tray: "tray.full.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .focus: "timer"
        case .shortcuts: "square.stack.3d.up.fill"
        }
    }
}

/// 노치가 닫혀 있을 때 양옆으로 잠깐 펼쳐지는 알림.
struct HUDEvent: Equatable {
    enum Kind: Equatable {
        case volume(level: Float, muted: Bool)
        case brightness(level: Float)
        case power(level: Int, charging: Bool)
        case bluetooth(name: String, connected: Bool)
        /// 오디오 기기 연결: 노치가 아래로 펼쳐지며 배터리를 보여 준다.
        case device(AudioDevice)
        case timerFinished(label: String)
        case downloadDone(name: String)
        /// Claude Code가 응답을 마침: 노치가 아래로 펼쳐지며 프로젝트와 마지막 응답 첫 줄을 보여 준다.
        case claudeDone(project: String, summary: String)
        /// 덮어도 계속 실행을 켜고 덮었다가 열었을 때의 결과.
        case lidReport(KeepAwakeStore.LidReport)
    }
    let kind: Kind
    let id = UUID()
}

/// 닫힌 노치 양옆에 상시 표시되는 활동.
enum LiveActivity: Equatable {
    case media
    case timer
    case download
    /// Claude Code가 작업 중이거나 확인을 기다림.
    case claude
}

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var state: NotchState = .closed
    var tab: NotchTab = .home
    var hud: HUDEvent?
    var notchSize = CGSize(width: 190, height: 32)
    var isDropTargeted = false
    /// 텍스트 입력 중에는 마우스가 벗어나도 닫지 않는다.
    var isEditingText = false
    /// 우클릭 메뉴가 떠 있는 동안에는 닫지 않는다.
    var isMenuOpen = false

    let settings = AppSettings()

    let media = MediaController()
    let tray = TrayStore()
    let clipboard = ClipboardStore()
    let calendar = CalendarStore()
    let weather = WeatherStore()
    let timers = TimersStore()
    let todos = TodoStore()
    let power = PowerMonitor()
    let keepAwake = KeepAwakeStore()
    let claude = ClaudeLimitsStore()
    let stats = SystemStats()
    let devices = AudioDeviceStore()
    let downloads = DownloadsMonitor()
    let shortcuts = ShortcutsStore()
    @ObservationIgnored private let claudeEvents = ClaudeEventsWatcher()
    let claudeSessions = ClaudeSessionsStore()
    let spectrum = AudioSpectrum()
    @ObservationIgnored private var spectrumTimer: Timer?

    @ObservationIgnored private let volume = VolumeMonitor()
    @ObservationIgnored private let brightness = BrightnessMonitor()
    @ObservationIgnored private let bluetooth = BluetoothMonitor()
    @ObservationIgnored private var hudTask: Task<Void, Never>?
    /// 노치가 닫히거나 알림이 사라져 작아질 때(창 다시 그리기용).
    @ObservationIgnored var onCollapse: (() -> Void)?

    private init() {}

    func start() {
        clipboard.start(settings: settings)
        calendar.start()
        weather.start(settings: settings)
        claude.start(settings: settings)
        stats.start(settings: settings)

        timers.start(settings: settings)
        timers.onFinish = { [weak self] label in self?.showHUD(.timerFinished(label: label)) }

        downloads.onFinish = { [weak self] name in self?.showHUD(.downloadDone(name: name)) }

        claudeEvents.onEvent = { [weak self] event in
            guard let self else { return }
            self.claudeSessions.handle(event)
            guard event.kind == .stop, self.settings.claudeDoneAlert else { return }
            if self.settings.claudeDoneSound { NSSound(named: "Hero")?.play() }
            self.showHUD(.claudeDone(project: event.project, summary: event.summary))
        }
        claudeEvents.start()

        // 음악이 재생 중이고 노치 옆 이퀄라이저가 보일 때만 소리를 분석한다.
        spectrumTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateSpectrum() }
        }

        volume.onChange = { [weak self] level, muted in
            Task { @MainActor in
                guard let self, self.settings.hudVolume else { return }
                self.showHUD(.volume(level: level, muted: muted))
            }
        }
        volume.start()

        brightness.onChange = { [weak self] level in
            Task { @MainActor in
                guard let self, self.settings.hudBrightness else { return }
                self.showHUD(.brightness(level: level))
            }
        }
        brightness.start()

        power.onPlugChange = { [weak self] level, charging in
            guard let self else { return }
            self.keepAwake.check()
            guard self.settings.hudPower else { return }
            self.showHUD(.power(level: level, charging: charging))
        }
        power.start()
        keepAwake.prepare(power: power)
        keepAwake.onLidReport = { [weak self] report in self?.showWhenUnlocked(.lidReport(report)) }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let kind = self.hudAfterUnlock else { return }
                self.hudAfterUnlock = nil
                self.showHUDSoon(kind)
            }
        }

        bluetooth.onChange = { [weak self] event in
            Task { @MainActor in
                guard let self else { return }
                if event.connected {
                    self.devices.didConnect(name: event.name, address: event.address)
                    if !event.isInitial, self.settings.hudBluetooth, let device = self.devices.connected {
                        self.showHUD(.device(device))
                    }
                } else {
                    self.devices.didDisconnect(address: event.address)
                    if self.settings.hudBluetooth {
                        self.showHUD(.bluetooth(name: event.name, connected: false))
                    }
                }
            }
        }
        // 배터리 값이 늦게 들어오면 떠 있는 연결 알림을 그 자리에서 갱신한다.
        devices.onUpdate = { [weak self] device in
            guard let self, case let .device(shown)? = self.hud?.kind, shown.address == device.address else { return }
            self.hud = HUDEvent(kind: .device(device))
        }

        // 처음 실행이면 초기 설정에서 권한을 고른 뒤에 시작한다(권한 창이 한꺼번에 뜨지 않도록).
        if OnboardingWindowController.isCompleted { startPermissionedServices() }
    }

    @ObservationIgnored private var permissionedStarted = false

    /// 권한이 필요한 기능(음악 앱 제어, 다운로드 폴더, 블루투스).
    func startPermissionedServices() {
        guard !permissionedStarted else { return }
        permissionedStarted = true
        media.start()
        downloads.start(settings: settings)
        bluetooth.start()
    }

    private func updateSpectrum() {
        let wanted = settings.realVisualizer && state == .closed && hud == nil && liveActivity == .media
        if wanted { spectrum.start() } else { spectrum.stop() }
    }

    // MARK: - 상태 전환

    func open(tab: NotchTab? = nil) {
        if let tab, settings.isTabVisible(tab) {
            self.tab = tab
        } else if state != .open && !settings.rememberTab {
            self.tab = .home
        }
        if !settings.isTabVisible(self.tab) { self.tab = .home }
        guard state != .open else { return }
        state = .open
        hud = nil
        haptic()
    }

    func select(_ tab: NotchTab) {
        guard tab != self.tab, settings.isTabVisible(tab) else { return }
        haptic()
        self.tab = tab
    }

    var visibleTabs: [NotchTab] { NotchTab.allCases.filter(settings.isTabVisible) }

    func haptic() {
        guard settings.haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    func close() {
        guard state != .closed else { return }
        state = .closed
        isEditingText = false
        onCollapse?()
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    @ObservationIgnored private var hudAfterUnlock: HUDEvent.Kind?

    /// 잠금 화면에서는 노치가 보이지 않으므로 잠금이 풀린 뒤에 띄운다.
    private func showWhenUnlocked(_ kind: HUDEvent.Kind) {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        if session?["CGSSessionScreenIsLocked"] as? Bool == true {
            hudAfterUnlock = kind
        } else {
            showHUDSoon(kind)
        }
    }

    /// 화면이 켜지거나 잠금이 풀리는 동안 지나가지 않도록 잠깐 기다렸다가 띄운다.
    private func showHUDSoon(_ kind: HUDEvent.Kind) {
        Task {
            try? await Task.sleep(for: .seconds(1))
            showHUD(kind)
        }
    }

    func showHUD(_ kind: HUDEvent.Kind) {
        guard state == .closed else { return }
        hud = HUDEvent(kind: kind)
        hudTask?.cancel()
        hudTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.duration(of: kind)))
            guard !Task.isCancelled else { return }
            self?.hud = nil
            self?.onCollapse?()
        }
    }

    private static func duration(of kind: HUDEvent.Kind) -> Double {
        switch kind {
        case .timerFinished: 4
        case .device: 5
        case .downloadDone: 3
        case .claudeDone, .lidReport: 6
        default: 1.8
        }
    }

    // MARK: - 크기

    /// 실제 노치 폭에 설정의 폭 보정을 더한 값.
    var closedNotchWidth: CGFloat { max(notchSize.width + CGFloat(settings.notchWidthAdjust), 80) }

    /// 유리 테마는 열렸을 때와 크게 펼친 알림에만 쓴다(닫힌 노치는 실제 노치와 이어지도록 항상 검정).
    var usesGlass: Bool { settings.theme == "glass" && (state == .open || isExpandedHUD) }

    /// 연결 알림처럼 노치 아래로 크게 펼쳐지는 알림인지.
    var isExpandedHUD: Bool {
        switch hud?.kind {
        case .device?, .claudeDone?, .lidReport?: return true
        default: return false
        }
    }

    var liveActivity: LiveActivity? {
        // 확인을 기다리는 Claude Code가 가장 급하다.
        if settings.claudeStatus && !claudeSessions.waiting.isEmpty { return .claude }
        if settings.activityTimer && timers.isRunning { return .timer }
        if settings.claudeStatus && !claudeSessions.working.isEmpty { return .claude }
        if settings.downloadsActivity && downloads.primary != nil { return .download }
        if settings.activityMedia && media.isPlaying { return .media }
        return nil
    }

    /// 닫힌 노치 양옆 날개 폭.
    /// 날개 안 내용은 노치 가장자리에서 8pt 떨어져 놓이므로 그만큼 더한다.
    var wingWidth: CGFloat {
        if hud != nil { return 94 }
        if liveActivity == .claude { return 74 }
        // 받은 용량(예: 125.4MB)이 노치에 가리지 않도록 넓힌다.
        if liveActivity == .download { return 80 }
        if liveActivity != nil { return notchSize.height + 18 }
        return 0
    }

    /// 지금 그려지는 노치 몸통 크기(귀 모양 제외).
    var bodySize: CGSize {
        switch state {
        case .open:
            if tab == .focus {
                // 켜 둔 카드 수에 맞춰 폭을 정한다.
                let cards = settings.visibleFocusCards
                let content = cards.reduce(0) { $0 + $1.width } + CGFloat(max(cards.count - 1, 0)) * 10
                let full = NotchGeometry.openSize(for: .focus)
                return CGSize(width: max(content + 32, 420), height: full.height)
            }
            if tab == .media {
                // 켜 둔 카드 수에 맞춰 폭을 정한다.
                let cards = settings.visibleMediaCards
                let content = cards.reduce(0) { $0 + $1.width } + CGFloat(max(cards.count - 1, 0)) * 10
                let full = NotchGeometry.openSize(for: .media)
                return CGSize(width: max(content + 32, 420), height: full.height)
            }
            if tab == .home {
                // 켜 둔 타일 수에 맞춰 폭을 정한다.
                let tiles = settings.visibleTiles
                let content = tiles.reduce(0) { $0 + $1.width } + CGFloat(max(tiles.count - 1, 0)) * 10
                let full = NotchGeometry.openSize(for: .home)
                return CGSize(width: max(content + 32, 420), height: full.height)
            }
            return NotchGeometry.openSize(for: tab)
        case .closed:
            if isExpandedHUD {
                return CGSize(width: max(notchSize.width + 200, 420), height: notchSize.height + 76)
            }
            return CGSize(width: closedNotchWidth + wingWidth * 2, height: notchSize.height)
        }
    }

    var topRadius: CGFloat {
        if state == .open { return NotchGeometry.openTopRadius }
        return isExpandedHUD ? 10 : NotchGeometry.closedTopRadius
    }
    var bottomRadius: CGFloat {
        if state == .open { return CGFloat(settings.openCornerRadius) }
        return isExpandedHUD ? 24 : NotchGeometry.closedBottomRadius
    }

    /// 마우스 판정에 쓰는 전체 크기(귀와 아래 메뉴 포함).
    var hitSize: CGSize {
        let menu = state == .open ? NotchGeometry.menuGap + NotchGeometry.menuHeight : 0
        return CGSize(width: bodySize.width + topRadius * 2, height: bodySize.height + menu)
    }
}
