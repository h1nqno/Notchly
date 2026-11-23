import Foundation

/// Claude Code와 Notchly를 연결한다(앱 안에 넣어 둔 스크립트를 ~/.claude 에 설치하고 설정에 등록).
/// scripts/install-claude-statusline.sh, scripts/install-claude-hook.sh 와 같은 일을 한다.
/// - settings.json 은 고치기 전에 백업하고, Notchly 항목만 추가한다(다른 설정·훅은 그대로).
enum ClaudeIntegration {
    static let hookEvents = [
        "UserPromptSubmit", "PermissionRequest", "PostToolUse", "PostToolUseFailure",
        "Notification", "Stop", "SessionEnd",
    ]

    enum IntegrationError: LocalizedError {
        case missingScript(String)
        case invalidSettings
        case otherStatusLine(String)

        var errorDescription: String? {
            switch self {
            case let .missingScript(name): "앱 안에서 \(name) 를 찾을 수 없어요"
            case .invalidSettings: "~/.claude/settings.json 형식이 올바르지 않아 고치지 않았어요"
            case let .otherStatusLine(command): "이미 다른 상태 표시줄이 있어요: \(command)"
            }
        }
    }

    enum StatusLineState: Equatable {
        case connected
        case notConnected
        case other(String)
    }

    private static var claudeDir: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude", isDirectory: true)
    }
    private static var settingsURL: URL { claudeDir.appendingPathComponent("settings.json") }
    static var hookTarget: URL { claudeDir.appendingPathComponent("notchly-hook.sh") }
    static var statusLineTarget: URL { claudeDir.appendingPathComponent("notchly-statusline.sh") }

    /// 스크립트가 JSON을 다루는 데 쓰는 jq가 있는지.
    static var jqAvailable: Bool {
        ["/usr/bin/jq", "/opt/homebrew/bin/jq", "/usr/local/bin/jq"].contains {
            FileManager.default.isExecutableFile(atPath: $0)
        }
    }

    // MARK: 상태

    static var hooksConnected: Bool {
        guard FileManager.default.fileExists(atPath: hookTarget.path),
              let settings = try? loadSettings(),
              let hooks = settings["hooks"] as? [String: Any] else { return false }
        return hookEvents.allSatisfy { contains(hooks[$0], command: hookTarget.path) }
    }

    static var statusLineState: StatusLineState {
        guard let settings = try? loadSettings(),
              let statusLine = settings["statusLine"] as? [String: Any],
              let command = statusLine["command"] as? String else { return .notConnected }
        if command == statusLineTarget.path {
            return FileManager.default.fileExists(atPath: command) ? .connected : .notConnected
        }
        return .other(command)
    }

    // MARK: 연결

    static func connectHooks() throws {
        try install(resource: "claude-hook", to: hookTarget)
        var settings = try loadSettings()
        var hooks = settings["hooks"] as? [String: Any] ?? [:]
        for event in hookEvents where !contains(hooks[event], command: hookTarget.path) {
            var entries = hooks[event] as? [Any] ?? []
            entries.append(["hooks": [["type": "command", "command": hookTarget.path]]])
            hooks[event] = entries
        }
        settings["hooks"] = hooks
        try save(settings)
    }

    /// 다른 상태 표시줄이 이미 있으면 force 없이는 바꾸지 않는다.
    static func connectStatusLine(force: Bool = false) throws {
        if case let .other(command) = statusLineState, !force {
            throw IntegrationError.otherStatusLine(command)
        }
        try install(resource: "claude-statusline", to: statusLineTarget)
        var settings = try loadSettings()
        settings["statusLine"] = ["type": "command", "command": statusLineTarget.path]
        try save(settings)
    }

    // MARK: 내부

    private static func contains(_ entries: Any?, command: String) -> Bool {
        guard let entries = entries as? [[String: Any]] else { return false }
        return entries.contains { entry in
            (entry["hooks"] as? [[String: Any]])?.contains { $0["command"] as? String == command } ?? false
        }
    }

    private static func install(resource: String, to target: URL) throws {
        guard let source = Bundle.main.url(forResource: resource, withExtension: "sh") else {
            throw IntegrationError.missingScript(resource + ".sh")
        }
        let fm = FileManager.default
        try fm.createDirectory(at: claudeDir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: target.path) { try fm.removeItem(at: target) }
        try fm.copyItem(at: source, to: target)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
    }

    private static func loadSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return [:] }
        let data = try Data(contentsOf: settingsURL)
        if data.isEmpty { return [:] }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw IntegrationError.invalidSettings
        }
        return object
    }

    private static func save(_ settings: [String: Any]) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: settingsURL.path) {
            let backup = claudeDir.appendingPathComponent("settings.json.notchly-backup")
            if fm.fileExists(atPath: backup.path) { try fm.removeItem(at: backup) }
            try fm.copyItem(at: settingsURL, to: backup)
        }
        let data = try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .withoutEscapingSlashes])
        try data.write(to: settingsURL, options: .atomic)
    }
}
