import SwiftUI

enum NotchState: Equatable {
    case closed
    case open
}

enum NotchTab: String, CaseIterable, Identifiable {
    case home, media, tray, clipboard, focus
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "홈"
        case .media: "미디어"
        case .tray: "트레이"
        case .clipboard: "클립보드"
        case .focus: "집중"
        }
    }

    var symbol: String {
        switch self {
        case .home: "gauge.with.dots.needle.67percent"
        case .media: "play.circle.fill"
        case .tray: "tray.full.fill"
        case .clipboard: "doc.on.clipboard.fill"
        case .focus: "timer"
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
        case timerFinished
    }
    let kind: Kind
    let id = UUID()
}

/// 닫힌 노치 양옆에 상시 표시되는 활동.
enum LiveActivity: Equatable {
    case media
    case timer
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
    let timer = FocusTimer()
    let todos = TodoStore()
    let power = PowerMonitor()
    let claude = ClaudeLimitsStore()
    let stats = SystemStats()
    let devices = AudioDeviceStore()

    @ObservationIgnored private let volume = VolumeMonitor()
    @ObservationIgnored private let brightness = BrightnessMonitor()
    @ObservationIgnored private let bluetooth = BluetoothMonitor()
    @ObservationIgnored private var hudTask: Task<Void, Never>?
    /// 노치가 닫히거나 알림이 사라져 작아질 때(창 다시 그리기용).
    @ObservationIgnored var onCollapse: (() -> Void)?

    private init() {}

    func start() {
        media.start()
        clipboard.start(settings: settings)
        calendar.start()
        weather.start()
        claude.start()
        stats.start(settings: settings)

        timer.onFinish = { [weak self] in self?.showHUD(.timerFinished) }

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
            guard let self, self.settings.hudPower else { return }
            self.showHUD(.power(level: level, charging: charging))
        }
        power.start()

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
        bluetooth.start()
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
        default: 1.8
        }
    }

    // MARK: - 크기

    /// 연결 알림처럼 노치 아래로 크게 펼쳐지는 알림인지.
    var isExpandedHUD: Bool {
        if case .device? = hud?.kind { return true }
        return false
    }

    var liveActivity: LiveActivity? {
        if settings.activityTimer && timer.isRunning { return .timer }
        if settings.activityMedia && media.isPlaying { return .media }
        return nil
    }

    /// 닫힌 노치 양옆 날개 폭.
    var wingWidth: CGFloat {
        if hud != nil { return 86 }
        if liveActivity != nil { return notchSize.height + 10 }
        return 0
    }

    /// 지금 그려지는 노치 몸통 크기(귀 모양 제외).
    var bodySize: CGSize {
        switch state {
        case .open:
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
            return CGSize(width: notchSize.width + wingWidth * 2, height: notchSize.height)
        }
    }

    var topRadius: CGFloat {
        if state == .open { return NotchGeometry.openTopRadius }
        return isExpandedHUD ? 10 : NotchGeometry.closedTopRadius
    }
    var bottomRadius: CGFloat {
        if state == .open { return NotchGeometry.openBottomRadius }
        return isExpandedHUD ? 24 : NotchGeometry.closedBottomRadius
    }

    /// 마우스 판정에 쓰는 전체 크기(귀와 아래 메뉴 포함).
    var hitSize: CGSize {
        let menu = state == .open ? NotchGeometry.menuGap + NotchGeometry.menuHeight : 0
        return CGSize(width: bodySize.width + topRadius * 2, height: bodySize.height + menu)
    }
}
