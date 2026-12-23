import Foundation
import ServiceManagement

/// 홈 탭에 놓을 수 있는 타일.
enum HomeTile: String, CaseIterable, Identifiable {
    case cpu, memory, network, power, claude
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "메모리"
        case .network: "네트워크"
        case .power: "전력"
        case .claude: "Claude 사용량"
        }
    }

    var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .network: "arrow.up.arrow.down"
        case .power: "bolt.fill"
        case .claude: "sparkle"
        }
    }

    var width: CGFloat {
        switch self {
        case .network: 140
        case .claude: 220
        default: 110
        }
    }
}

/// 미디어 탭에 놓을 수 있는 카드.
enum MediaCard: String, CaseIterable, Identifiable {
    case music, calendar, weather
    var id: String { rawValue }

    var title: String {
        switch self {
        case .music: "음악"
        case .calendar: "캘린더"
        case .weather: "날씨"
        }
    }

    var symbol: String {
        switch self {
        case .music: "music.note"
        case .calendar: "calendar"
        case .weather: "cloud.sun.fill"
        }
    }

    var width: CGFloat {
        switch self {
        case .music: 290
        case .calendar: 270
        case .weather: 150
        }
    }
}

/// 집중 탭에 놓을 수 있는 카드.
enum FocusCard: String, CaseIterable, Identifiable {
    case timerSetup, runningTimers, todo, keepAwake
    var id: String { rawValue }

    var title: String {
        switch self {
        case .timerSetup: "타이머 설정"
        case .runningTimers: "진행 중인 타이머"
        case .todo: "할 일"
        case .keepAwake: "덮어도 계속 실행"
        }
    }

    var symbol: String {
        switch self {
        case .timerSetup: "timer"
        case .runningTimers: "list.bullet.rectangle"
        case .todo: "checklist"
        case .keepAwake: "laptopcomputer"
        }
    }

    var width: CGFloat {
        switch self {
        case .timerSetup: 330
        case .runningTimers: 210
        case .todo: 250
        case .keepAwake: 160
        }
    }
}

/// 설정 창에서 바꾸는 값. 바뀌는 즉시 UserDefaults에 저장되고 화면에 반영된다.
@MainActor
@Observable
final class AppSettings {
    // 일반
    var openOnHover: Bool { didSet { save(openOnHover, "general.openOnHover") } }
    var openDelay: Double { didSet { save(openDelay, "general.openDelay") } }
    var closeDelay: Double { didSet { save(closeDelay, "general.closeDelay") } }
    var haptics: Bool { didSet { save(haptics, "general.haptics") } }
    var rememberTab: Bool { didSet { save(rememberTab, "general.rememberTab") } }

    // 탭
    var hiddenTabs: Set<String> { didSet { save(Array(hiddenTabs), "tabs.hidden") } }

    // 라이브 액티비티·알림
    var activityMedia: Bool { didSet { save(activityMedia, "activity.media") } }
    var realVisualizer: Bool { didSet { save(realVisualizer, "activity.realVisualizer") } }
    var activityTimer: Bool { didSet { save(activityTimer, "activity.timer") } }
    var hudVolume: Bool { didSet { save(hudVolume, "hud.volume") } }
    var hudBrightness: Bool { didSet { save(hudBrightness, "hud.brightness") } }
    var hudPower: Bool { didSet { save(hudPower, "hud.power") } }
    var hudBluetooth: Bool { didSet { save(hudBluetooth, "hud.bluetooth") } }

    // 홈
    var hiddenTiles: Set<String> { didSet { save(Array(hiddenTiles), "home.hiddenTiles") } }
    var statsInterval: Double { didSet { save(statsInterval, "home.statsInterval") } }

    // 화면·외형
    var hideInFullscreen: Bool { didSet { save(hideInFullscreen, "general.hideInFullscreen") } }
    var theme: String { didSet { save(theme, "appearance.theme") } }          // "black" | "glass"
    var openCornerRadius: Double { didSet { save(openCornerRadius, "appearance.corner") } }
    var shadowEnabled: Bool { didSet { save(shadowEnabled, "appearance.shadow") } }
    var notchWidthAdjust: Double { didSet { save(notchWidthAdjust, "appearance.widthAdjust") } }

    // 다운로드
    var downloadsActivity: Bool { didSet { save(downloadsActivity, "activity.downloads") } }

    // 타이머 알람
    var alarmSound: String { didSet { save(alarmSound, "timer.sound") } }
    var alarmRepeat: Int { didSet { save(alarmRepeat, "timer.repeat") } }

    // 단축어
    var pinnedShortcuts: [String] { didSet { save(pinnedShortcuts, "shortcuts.pinned") } }

    // Claude Code 작업 완료 알림
    var claudeDoneAlert: Bool { didSet { save(claudeDoneAlert, "claude.doneAlert") } }
    var claudeDoneSound: Bool { didSet { save(claudeDoneSound, "claude.doneSound") } }
    var claudeStatus: Bool { didSet { save(claudeStatus, "claude.status") } }

    /// 홈의 Claude 타일에서 주간 한도와 함께 보여 줄 한도(5시간 또는 Fable).
    var claudeHomeLimit: ClaudeLimit { didSet { save(claudeHomeLimit.rawValue, "claude.homeLimit") } }

    // 집중 탭
    var hiddenFocusCards: Set<String> { didSet { save(Array(hiddenFocusCards), "focus.hiddenCards") } }

    // 미디어 탭
    var hiddenMediaCards: Set<String> { didSet { save(Array(hiddenMediaCards), "media.hiddenCards") } }
    var weatherCity: String { didSet { save(weatherCity, "weather.city") } }
    var weatherLatitude: Double { didSet { save(weatherLatitude, "weather.lat") } }
    var weatherLongitude: Double { didSet { save(weatherLongitude, "weather.lon") } }

    // 클립보드
    var clipboardEnabled: Bool { didSet { save(clipboardEnabled, "clipboard.enabled") } }
    var clipboardLimit: Int { didSet { save(clipboardLimit, "clipboard.limit") } }

    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        let d = UserDefaults.standard
        func bool(_ key: String, _ fallback: Bool = true) -> Bool { d.object(forKey: key) as? Bool ?? fallback }
        openOnHover = bool("general.openOnHover")
        openDelay = d.object(forKey: "general.openDelay") as? Double ?? 0.12
        closeDelay = d.object(forKey: "general.closeDelay") as? Double ?? 0.3
        haptics = bool("general.haptics")
        rememberTab = bool("general.rememberTab")
        hiddenTabs = Set(d.stringArray(forKey: "tabs.hidden") ?? [])
        activityMedia = bool("activity.media")
        activityTimer = bool("activity.timer")
        realVisualizer = bool("activity.realVisualizer")
        hudVolume = bool("hud.volume")
        hudBrightness = bool("hud.brightness")
        hudPower = bool("hud.power")
        hudBluetooth = bool("hud.bluetooth")
        hiddenTiles = Set(d.stringArray(forKey: "home.hiddenTiles") ?? [])
        statsInterval = d.object(forKey: "home.statsInterval") as? Double ?? 2
        hideInFullscreen = bool("general.hideInFullscreen")
        theme = d.string(forKey: "appearance.theme") ?? "black"
        openCornerRadius = d.object(forKey: "appearance.corner") as? Double ?? 26
        shadowEnabled = bool("appearance.shadow")
        notchWidthAdjust = d.object(forKey: "appearance.widthAdjust") as? Double ?? 0
        downloadsActivity = bool("activity.downloads")
        alarmSound = d.string(forKey: "timer.sound") ?? "Glass"
        alarmRepeat = d.object(forKey: "timer.repeat") as? Int ?? 3
        pinnedShortcuts = d.stringArray(forKey: "shortcuts.pinned") ?? []
        claudeDoneAlert = bool("claude.doneAlert")
        claudeDoneSound = bool("claude.doneSound", false)
        claudeStatus = bool("claude.status")
        claudeHomeLimit = d.string(forKey: "claude.homeLimit").flatMap(ClaudeLimit.init) ?? .fiveHour
        hiddenFocusCards = Set(d.stringArray(forKey: "focus.hiddenCards") ?? [])
        hiddenMediaCards = Set(d.stringArray(forKey: "media.hiddenCards") ?? [])
        weatherCity = d.string(forKey: "weather.city") ?? "서울"
        weatherLatitude = d.object(forKey: "weather.lat") as? Double ?? 37.57
        weatherLongitude = d.object(forKey: "weather.lon") as? Double ?? 126.98
        clipboardEnabled = bool("clipboard.enabled")
        clipboardLimit = d.object(forKey: "clipboard.limit") as? Int ?? 40
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }

    // MARK: - 편의

    func isTabVisible(_ tab: NotchTab) -> Bool {
        tab == .home || !hiddenTabs.contains(tab.rawValue)
    }

    func setTab(_ tab: NotchTab, visible: Bool) {
        guard tab != .home else { return }
        if visible { hiddenTabs.remove(tab.rawValue) } else { hiddenTabs.insert(tab.rawValue) }
    }

    func isTileVisible(_ tile: HomeTile) -> Bool {
        !hiddenTiles.contains(tile.rawValue)
    }

    func setTile(_ tile: HomeTile, visible: Bool) {
        if visible { hiddenTiles.remove(tile.rawValue) } else { hiddenTiles.insert(tile.rawValue) }
    }

    func isFocusCardVisible(_ card: FocusCard) -> Bool {
        !hiddenFocusCards.contains(card.rawValue)
    }

    func setFocusCard(_ card: FocusCard, visible: Bool) {
        if visible { hiddenFocusCards.remove(card.rawValue) } else { hiddenFocusCards.insert(card.rawValue) }
    }

    var visibleFocusCards: [FocusCard] {
        FocusCard.allCases.filter(isFocusCardVisible)
    }

    func isMediaCardVisible(_ card: MediaCard) -> Bool {
        !hiddenMediaCards.contains(card.rawValue)
    }

    func setMediaCard(_ card: MediaCard, visible: Bool) {
        if visible { hiddenMediaCards.remove(card.rawValue) } else { hiddenMediaCards.insert(card.rawValue) }
    }

    var visibleMediaCards: [MediaCard] {
        MediaCard.allCases.filter(isMediaCardVisible)
    }

    var visibleTiles: [HomeTile] {
        HomeTile.allCases.filter(isTileVisible)
    }
}

/// 로그인 시 실행.
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// 실패하면 false.
    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            return false
        }
    }
}
