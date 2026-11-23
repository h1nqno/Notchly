import SwiftUI

/// 처음 실행할 때 보여 주는 초기 설정(환영 → 권한 → Claude Code 연결 → 마무리).
struct OnboardingView: View {
    enum Step: Int, CaseIterable {
        case welcome, permissions, claude, finish
    }

    @State private var step: Step = .welcome
    @State private var permissions = PermissionsCenter()
    let onFinish: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch step {
                case .welcome: WelcomeStep()
                case .permissions: PermissionsStep(center: permissions)
                case .claude: ClaudeStep()
                case .finish: FinishStep()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)

            Divider()
            HStack {
                HStack(spacing: 6) {
                    ForEach(Step.allCases, id: \.self) { item in
                        Capsule()
                            .fill(item == step ? Color.accentColor : Color.secondary.opacity(0.3))
                            .frame(width: item == step ? 18 : 6, height: 6)
                    }
                }
                Spacer()
                if step != .welcome {
                    Button("이전") { move(-1) }
                }
                if step == .finish {
                    Button("시작하기", action: onFinish)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button(step == .welcome ? "설정 시작" : "다음") { move(1) }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(16)
        }
        .frame(width: 620, height: 540)
        .animation(.snappy, value: step)
        .onAppear { permissions.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            permissions.refresh()
        }
    }

    private func move(_ delta: Int) {
        guard let next = Step(rawValue: step.rawValue + delta) else { return }
        step = next
        permissions.refresh()
    }
}

// MARK: - 단계

private struct StepHeader: View {
    /// nil이면 앱 아이콘을 보여 준다.
    var symbol: String?
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 8) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.tint)
                    .padding(.bottom, 2)
            } else {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 88, height: 88)
            }
            Text(title).font(.title2.weight(.bold))
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 28)
        .padding(.horizontal, 40)
    }
}

private struct WelcomeStep: View {
    var body: some View {
        VStack(spacing: 24) {
            StepHeader(
                symbol: nil,
                title: "Notchly에 오신 걸 환영해요",
                subtitle: "노치를 음악, 시스템 상태, 파일 트레이, 타이머, Claude Code 알림을 보여 주는 작은 공간으로 바꿔 줘요."
            )
            VStack(alignment: .leading, spacing: 12) {
                feature("cursorarrow.motionlines", "노치에 마우스를 올리면 열리고, 벗어나면 닫혀요")
                feature("cursorarrow.click.2", "노치를 우클릭하면 탭 이동, 설정, 종료 메뉴가 나와요")
                feature("doc.on.doc", "파일을 노치로 끌어오면 트레이에 담겨요")
                feature("checkmark.shield", "몇 가지 권한과 Claude Code 연결만 하면 준비 끝이에요")
            }
            .padding(.horizontal, 70)
        }
    }

    private func feature(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
                .foregroundStyle(.tint)
            Text(text)
        }
    }
}

private struct PermissionsStep: View {
    let center: PermissionsCenter

    var body: some View {
        VStack(spacing: 16) {
            StepHeader(
                symbol: "lock.shield",
                title: "권한 허용",
                subtitle: "쓰려는 기능의 권한만 허용하세요. 나중에 시스템 설정에서 바꿀 수 있어요."
            )
            VStack(spacing: 0) {
                ForEach(PermissionsCenter.Item.allCases) { item in
                    row(item)
                    if item != PermissionsCenter.Item.allCases.last { Divider().padding(.leading, 44) }
                }
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
            .padding(.horizontal, 30)
        }
    }

    private func row(_ item: PermissionsCenter.Item) -> some View {
        let status = center.statuses[item] ?? .notDetermined
        return HStack(spacing: 12) {
            Image(systemName: item.symbol)
                .frame(width: 22)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.body.weight(.medium))
                Group {
                    if case let .unavailable(message) = status { Text(message) } else { Text(item.detail) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            switch status {
            case .granted:
                Label("허용됨", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .requested:
                HStack(spacing: 8) {
                    Label("요청함", systemImage: "checkmark.circle")
                        .foregroundStyle(.secondary)
                    // 허용 여부를 앱이 알 수 없어서 시스템 설정의 해당 위치를 바로 연다.
                    Button("확인") { center.openSettings(for: item) }
                        .help("시스템 설정 → 화면 및 시스템 오디오 녹음 → 시스템 오디오 녹음만에서 Notchly가 켜져 있는지 확인하세요.")
                }
            case .denied:
                Button("시스템 설정 열기") { center.openSettings(for: item) }
            case .notDetermined, .unavailable:
                Button("허용") { center.request(item) }
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
    }
}

private struct ClaudeStep: View {
    @State private var hooks = ClaudeIntegration.hooksConnected
    @State private var statusLine = ClaudeIntegration.statusLineState
    @State private var error: String?

    var body: some View {
        VStack(spacing: 16) {
            StepHeader(
                symbol: "sparkle",
                title: "Claude Code 연결",
                subtitle: "Claude Code를 쓴다면 연결하세요. 작업 상태·완료 알림과 요금제 사용량이 노치에 보여요. 쓰지 않는다면 건너뛰어도 돼요."
            )
            VStack(spacing: 0) {
                row(
                    title: "작업 상태·완료 알림",
                    detail: "작업 중, 권한 확인 필요, 작업 완료를 노치에 보여 줘요",
                    connected: hooks,
                    action: { connect { try ClaudeIntegration.connectHooks() } }
                )
                Divider().padding(.leading, 12)
                row(
                    title: "요금제 사용량(5시간·주간)",
                    detail: statusLineDetail,
                    connected: statusLine == .connected,
                    action: { connect { try ClaudeIntegration.connectStatusLine(force: true) } }
                )
            }
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(0.08)))
            .padding(.horizontal, 30)

            VStack(alignment: .leading, spacing: 6) {
                if !ClaudeIntegration.jqAvailable {
                    Label("이 Mac에는 jq가 없어요. 터미널에서 brew install jq 를 실행한 뒤 연결하세요.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                if let error {
                    Label(error, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                }
                Text("~/.claude/settings.json 을 백업한 뒤 Notchly 항목만 추가해요. 연결한 뒤에는 Claude Code 세션을 새로 시작하세요. 사용량은 터미널 Claude Code를 쓸 때 갱신돼요.")
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .padding(.horizontal, 34)
        }
    }

    private var statusLineDetail: String {
        if case let .other(command) = statusLine {
            return "다른 상태 표시줄을 쓰고 있어요(\((command as NSString).lastPathComponent)). 연결하면 바뀌어요"
        }
        return "터미널 Claude Code의 상태 표시줄로 사용률을 받아요"
    }

    private func row(title: String, detail: String, connected: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.body.weight(.medium))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if connected {
                Label("연결됨", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("연결", action: action)
                    .disabled(!ClaudeIntegration.jqAvailable)
            }
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func connect(_ work: () throws -> Void) {
        do {
            try work()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
        hooks = ClaudeIntegration.hooksConnected
        statusLine = ClaudeIntegration.statusLineState
    }
}

private struct FinishStep: View {
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    var body: some View {
        VStack(spacing: 22) {
            StepHeader(
                symbol: "checkmark.seal.fill",
                title: "준비됐어요",
                subtitle: "노치에 마우스를 올려 보세요. 설정은 노치를 우클릭해 언제든 바꿀 수 있어요."
            )
            Toggle("로그인할 때 Notchly 자동 실행", isOn: $launchAtLogin)
                .toggleStyle(.switch)
                .onChange(of: launchAtLogin) { _, enabled in
                    if !LaunchAtLogin.set(enabled) { launchAtLogin = LaunchAtLogin.isEnabled }
                }
            Text("초기 설정은 설정 → 일반에서 다시 열 수 있어요.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
