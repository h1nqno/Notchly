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

    @ObservationIgnored private let volume = VolumeMonitor()
    @ObservationIgnored private let brightness = BrightnessMonitor()
    @ObservationIgnored private let bluetooth = BluetoothMonitor()
    @ObservationIgnored private var hudTask: Task<Void, Never>?

    private var showVolumeHUD: Bool { Self.flag("hud.volume") }
    private var showBrightnessHUD: Bool { Self.flag("hud.brightness") }
    private var showPowerHUD: Bool { Self.flag("hud.power") }
    private var showBluetoothHUD: Bool { Self.flag("hud.bluetooth") }

    /// 설정 토글(기본값 켬). 설정 화면은 같은 키를 @AppStorage로 쓴다.
    static func flag(_ key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? true
    }

    private init() {}

    func start() {
        media.start()
        clipboard.start()
        calendar.start()
        weather.start()
        claude.start()
        stats.start()

        timer.onFinish = { [weak self] in self?.showHUD(.timerFinished) }

        volume.onChange = { [weak self] level, muted in
            Task { @MainActor in
                guard let self, self.showVolumeHUD else { return }
                self.showHUD(.volume(level: level, muted: muted))
            }
        }
        volume.start()

        brightness.onChange = { [weak self] level in
            Task { @MainActor in
                guard let self, self.showBrightnessHUD else { return }
                self.showHUD(.brightness(level: level))
            }
        }
        brightness.start()

        power.onPlugChange = { [weak self] level, charging in
            guard let self, self.showPowerHUD else { return }
            self.showHUD(.power(level: level, charging: charging))
        }
        power.start()

        bluetooth.onChange = { [weak self] name, connected in
            Task { @MainActor in
                guard let self, self.showBluetoothHUD else { return }
                self.showHUD(.bluetooth(name: name, connected: connected))
            }
        }
        bluetooth.start()
    }

    // MARK: - 상태 전환

    func open(tab: NotchTab? = nil) {
        if let tab { self.tab = tab }
        guard state != .open else { return }
        state = .open
        hud = nil
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    func close() {
        guard state != .closed else { return }
        state = .closed
        isEditingText = false
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    func showHUD(_ kind: HUDEvent.Kind) {
        guard state == .closed else { return }
        hud = HUDEvent(kind: kind)
        hudTask?.cancel()
        hudTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(kind == .timerFinished ? 4 : 1.8))
            guard !Task.isCancelled else { return }
            self?.hud = nil
        }
    }

    // MARK: - 크기

    var liveActivity: LiveActivity? {
        if timer.isRunning { return .timer }
        if media.isPlaying { return .media }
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
            return NotchGeometry.openSize(for: tab)
        case .closed:
            return CGSize(width: notchSize.width + wingWidth * 2, height: notchSize.height)
        }
    }

    var topRadius: CGFloat { state == .open ? NotchGeometry.openTopRadius : NotchGeometry.closedTopRadius }
    var bottomRadius: CGFloat { state == .open ? NotchGeometry.openBottomRadius : NotchGeometry.closedBottomRadius }

    /// 마우스 판정에 쓰는 전체 크기(귀와 아래 메뉴 포함).
    var hitSize: CGSize {
        let menu = state == .open ? NotchGeometry.menuGap + NotchGeometry.menuHeight : 0
        return CGSize(width: bodySize.width + topRadius * 2, height: bodySize.height + menu)
    }
}
