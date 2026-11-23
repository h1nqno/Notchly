import Foundation

/// Claude Code 훅(scripts/claude-hook.sh)이 남기는 알림 파일을 지켜본다.
/// 폴더에 파일이 생기면 바로 읽어 알리고 지운다.
@MainActor
final class ClaudeEventsWatcher {
    struct Event {
        enum Kind: String {
            case prompt      // 요청 시작
            case permission  // 권한 확인 창이 뜸
            case resume      // 권한을 받은 뒤 도구가 실행됨
            case notify      // 알림(권한 대기 등)
            case stop     // 응답 완료
            case end      // 세션 종료
        }
        let kind: Kind
        let session: String
        let project: String
        let summary: String
        let notice: String
    }

    var onEvent: ((Event) -> Void)?

    private var source: DispatchSourceFileSystemObject?
    private var fallbackTimer: Timer?

    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Notchly/events", isDirectory: true)
    }

    func start() {
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        // 앱이 꺼져 있던 동안 쌓인 오래된 알림은 띄우지 않고 지운다.
        drain(notify: false)

        let fd = open(Self.folder.path, O_EVTONLY)
        if fd >= 0 {
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated { self?.drain(notify: true) }
            }
            source.setCancelHandler { close(fd) }
            source.resume()
            self.source = source
        }
        // 폴더 감시가 놓치는 경우를 위한 보조 확인.
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.drain(notify: true) }
        }
    }

    private func drain(notify: Bool) {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: Self.folder.path) else { return }
        // 파일 이름이 claude-<시각>-<pid>.json 이라 이름순이 곧 시간순이다.
        let files = names.filter { $0.hasPrefix("claude-") && $0.hasSuffix(".json") }.sorted()
        for name in files {
            let url = Self.folder.appendingPathComponent(name)
            defer { try? fm.removeItem(at: url) }
            guard notify,
                  let data = try? Data(contentsOf: url),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            // 너무 오래된 알림(2분 이상)은 건너뛴다.
            if let time = object["time"] as? Double, Date().timeIntervalSince1970 - time > 120 { continue }
            let cwd = object["cwd"] as? String ?? ""
            let project = cwd.isEmpty ? "Claude Code" : URL(fileURLWithPath: cwd).lastPathComponent
            let session = (object["session"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? project
            // 모르는 이벤트는 무시한다(세션이 엉뚱하게 끝난 것으로 처리되지 않도록).
            guard let kind = Event.Kind(rawValue: object["event"] as? String ?? "") else { continue }
            onEvent?(Event(
                kind: kind,
                session: session,
                project: project,
                summary: object["summary"] as? String ?? "",
                notice: object["notice"] as? String ?? ""
            ))
        }
    }
}
