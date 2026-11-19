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
    var activityTimer: Bool { didSet { save(activityTimer, "activity.timer") } }
    var hudVolume: Bool { didSet { save(hudVolume, "hud.volume") } }
    var hudBrightness: Bool { didSet { save(hudBrightness, "hud.brightness") } }
    var hudPower: Bool { didSet { save(hudPower, "hud.power") } }
    var hudBluetooth: Bool { didSet { save(hudBluetooth, "hud.bluetooth") } }

    // 홈
    var hiddenTiles: Set<String> { didSet { save(Array(hiddenTiles), "home.hiddenTiles") } }
    var statsInterval: Double { didSet { save(statsInterval, "home.statsInterval") } }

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
        hudVolume = bool("hud.volume")
        hudBrightness = bool("hud.brightness")
        hudPower = bool("hud.power")
        hudBluetooth = bool("hud.bluetooth")
        hiddenTiles = Set(d.stringArray(forKey: "home.hiddenTiles") ?? [])
        statsInterval = d.object(forKey: "home.statsInterval") as? Double ?? 2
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
