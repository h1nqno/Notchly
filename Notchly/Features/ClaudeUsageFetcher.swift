import Foundation

/// 설치된 Claude Code에 요금제 사용량(/usage 화면과 같은 값)을 물어본다.
/// Fable 주간 한도는 상태 표시줄 JSON에 들어 있지 않아 이 방법으로만 받을 수 있다.
/// - 프롬프트를 보내지 않으므로 사용량을 쓰지 않는다.
/// - 로그인 정보는 Claude Code가 직접 쓰고, Notchly는 읽지 않는다.
enum ClaudeUsageFetcher {
    private static let request =
        #"{"type":"control_request","request_id":"notchly","request":{"subtype":"get_usage","skip_behaviors":true}}"# + "\n"

    /// 응답의 rate_limits. 설치본마다 차례로 시도하고 모두 실패하면 nil.
    static func fetch() async -> ClaudeLimitsStore.Snapshot? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                for executable in executables() {
                    if let limits = run(executable) {
                        continuation.resume(returning: ClaudeLimitsStore.Snapshot(usage: limits, at: .now))
                        return
                    }
                }
                continuation.resume(returning: nil)
            }
        }
    }

    /// 터미널에 설치한 Claude Code를 먼저 쓰고, 없으면 Claude 데스크톱 앱이 받아 둔 것을 최신 버전부터 쓴다.
    private static func executables() -> [URL] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        let installed = [
            home.appendingPathComponent(".local/bin/claude"),
            URL(fileURLWithPath: "/opt/homebrew/bin/claude"),
            URL(fileURLWithPath: "/usr/local/bin/claude"),
            home.appendingPathComponent(".claude/local/claude"),
        ]

        func children(_ url: URL) -> [URL] {
            (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)) ?? []
        }
        // claude-code/<버전>/<해시>/claude.app (예전에는 <버전>/claude.app)
        let bundled = children(home.appendingPathComponent("Library/Application Support/Claude/claude-code"))
            .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
            .flatMap { [$0] + children($0) }
            .map { $0.appendingPathComponent("claude.app/Contents/MacOS/claude") }

        return (installed + bundled).filter { fm.isExecutableFile(atPath: $0.path) }
    }

    private static func run(_ executable: URL) -> [String: Any]? {
        let process = Process()
        process.executableURL = executable
        // 설정 파일과 MCP를 읽지 않게 해서 사용자의 훅(Notchly 훅 포함)이 실행되지 않도록 한다.
        process.arguments = [
            "-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
            "--setting-sources", "", "--strict-mcp-config", "--no-session-persistence",
        ]
        process.currentDirectoryURL = ClaudeLimitsStore.fileURL.deletingLastPathComponent()
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        environment["DISABLE_AUTOUPDATER"] = "1"
        process.environment = environment

        // 실행 전에 요청을 써 두고 닫는다. 프로세스가 바로 죽어도 SIGPIPE가 나지 않는다.
        let input = Pipe()
        input.fileHandleForWriting.write(Data(request.utf8))
        try? input.fileHandleForWriting.close()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        do { try process.run() } catch { return nil }
        let timeout = DispatchWorkItem { process.terminate() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 20, execute: timeout)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timeout.cancel()
        return rateLimits(in: data)
    }

    /// 출력(줄마다 JSON 하나)에서 조회 응답을 찾는다. 구버전 CLI의 오류 응답이면 nil.
    static func rateLimits(in output: Data) -> [String: Any]? {
        for line in output.split(separator: UInt8(ascii: "\n")) {
            guard let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                  object["type"] as? String == "control_response",
                  let response = (object["response"] as? [String: Any])?["response"] as? [String: Any] else { continue }
            return response["rate_limits"] as? [String: Any]
        }
        return nil
    }
}
