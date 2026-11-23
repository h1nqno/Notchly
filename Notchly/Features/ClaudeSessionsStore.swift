import Foundation

/// 진행 중인 Claude Code 세션의 상태(작업 중 / 확인 필요).
@MainActor
@Observable
final class ClaudeSessionsStore {
    enum State: Equatable {
        case working
        case waiting(message: String)
    }

    struct Session: Identifiable, Equatable {
        let id: String
        var project: String
        var state: State
        var since: Date
    }

    private(set) var sessions: [String: Session] = [:]

    @ObservationIgnored private var cleanupTimer: Timer?

    init() {
        // 훅이 끝을 알리지 못한 채 남은 세션은 2시간 뒤 정리한다.
        cleanupTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let cutoff = Date().addingTimeInterval(-2 * 3600)
                self.sessions = self.sessions.filter { $0.value.since > cutoff }
            }
        }
    }

    /// 확인을 기다리는 세션(권한 요청 등).
    var waiting: [Session] {
        sessions.values.filter { if case .waiting = $0.state { true } else { false } }.sorted { $0.since < $1.since }
    }

    /// 작업 중인 세션.
    var working: [Session] {
        sessions.values.filter { $0.state == .working }.sorted { $0.since < $1.since }
    }

    var isActive: Bool { !sessions.isEmpty }

    func handle(_ event: ClaudeEventsWatcher.Event) {
        switch event.kind {
        case .prompt:
            sessions[event.session] = Session(id: event.session, project: event.project, state: .working, since: Date())
        case .permission:
            let started = sessions[event.session]?.since ?? Date()
            sessions[event.session] = Session(id: event.session, project: event.project,
                                              state: .waiting(message: event.summary), since: started)
        case .resume:
            guard var session = sessions[event.session] else { return }
            session.state = .working
            sessions[event.session] = session
        case .notify:
            switch event.notice {
            case "permission_prompt", "elicitation_dialog":
                let started = sessions[event.session]?.since ?? Date()
                sessions[event.session] = Session(id: event.session, project: event.project,
                                                  state: .waiting(message: event.summary), since: started)
            case "idle_prompt":
                sessions[event.session] = nil
            default:
                break
            }
        case .stop, .end:
            sessions[event.session] = nil
        }
    }

    static func elapsed(since date: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        return seconds >= 3600
            ? String(format: "%d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
            : String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
