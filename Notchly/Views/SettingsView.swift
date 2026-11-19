import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, tabs, activities, home, claude, clipboard, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "일반"
        case .tabs: "탭"
        case .activities: "라이브 액티비티·알림"
        case .home: "홈"
        case .claude: "Claude"
        case .clipboard: "클립보드·트레이"
        case .about: "정보"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .tabs: "rectangle.split.3x1.fill"
        case .activities: "bell.badge.fill"
        case .home: "gauge.with.dots.needle.67percent"
        case .claude: "sparkle"
        case .clipboard: "doc.on.clipboard.fill"
        case .about: "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .tabs: .blue
        case .activities: .red
        case .home: .green
        case .claude: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .clipboard: .purple
        case .about: .secondary
        }
    }
}

struct SettingsView: View {
    @State private var pane: SettingsPane = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $pane) { pane in
                Label {
                    Text(pane.title)
                } icon: {
                    Image(systemName: pane.symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(pane.tint.gradient))
                }
                .tag(pane)
            }
            .navigationSplitViewColumnWidth(200)
        } detail: {
            Group {
                switch pane {
                case .general: GeneralPane()
                case .tabs: TabsPane()
                case .activities: ActivitiesPane()
                case .home: HomePane()
                case .claude: ClaudePane()
                case .clipboard: ClipboardPane()
                case .about: AboutPane()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(pane.title)
        }
        .frame(minWidth: 680, minHeight: 460)
    }
}

// MARK: - 일반

private struct GeneralPane: View {
    @Environment(AppModel.self) private var model
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                Toggle("로그인 시 실행", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        if !LaunchAtLogin.set(enabled) { launchAtLogin = LaunchAtLogin.isEnabled }
                    }
            }
            Section {
                Toggle("마우스를 올리면 열기", isOn: $settings.openOnHover)
                LabeledContent("열리기까지 기다리는 시간") {
                    HStack {
                        Slider(value: $settings.openDelay, in: 0...0.6, step: 0.05)
                            .frame(width: 180)
                        Text(String(format: "%.2f초", settings.openDelay))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                .disabled(!settings.openOnHover)
                LabeledContent("마우스가 벗어난 뒤 닫히기까지") {
                    HStack {
                        Slider(value: $settings.closeDelay, in: 0...3, step: 0.1)
                            .frame(width: 180)
                        Text(String(format: "%.1f초", settings.closeDelay))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                Toggle("마지막으로 본 탭으로 열기", isOn: $settings.rememberTab)
            } header: {
                Text("노치 열기")
            } footer: {
                Text("끄면 노치를 클릭했을 때만 열립니다. 파일을 끌어오면 언제나 트레이가 열립니다.")
            }
            Section("피드백") {
                Toggle("햅틱 피드백", isOn: $settings.haptics)
            }
        }
    }
}

// MARK: - 탭

private struct TabsPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let settings = model.settings
        Form {
            Section {
                ForEach(NotchTab.allCases) { tab in
                    Toggle(isOn: Binding(
                        get: { settings.isTabVisible(tab) },
                        set: { settings.setTab(tab, visible: $0) }
                    )) {
                        Label(tab.title, systemImage: tab.symbol)
                    }
                    .disabled(tab == .home)
                }
            } header: {
                Text("하단 메뉴에 표시할 탭")
            } footer: {
                Text("홈 탭은 항상 표시됩니다. 숨긴 탭은 우클릭 메뉴에서도 빠집니다.")
            }
        }
    }
}

// MARK: - 라이브 액티비티·알림

private struct ActivitiesPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                Toggle(isOn: $settings.activityMedia) { Label("음악 재생 중", systemImage: "music.note") }
                Toggle(isOn: $settings.activityTimer) { Label("타이머 진행 중", systemImage: "timer") }
            } header: {
                Text("닫힌 노치 양옆에 계속 표시")
            }
            Section {
                Toggle(isOn: $settings.hudVolume) { Label("볼륨", systemImage: "speaker.wave.2.fill") }
                Toggle(isOn: $settings.hudBrightness) { Label("밝기", systemImage: "sun.max.fill") }
                Toggle(isOn: $settings.hudPower) { Label("충전기 연결·해제", systemImage: "bolt.fill") }
                Toggle(isOn: $settings.hudBluetooth) { Label("블루투스 오디오 기기", systemImage: "airpods") }
            } header: {
                Text("바뀔 때 잠깐 표시")
            } footer: {
                Text("macOS 기본 볼륨·밝기 표시는 함께 나타납니다.")
            }
        }
    }
}

// MARK: - 홈

private struct HomePane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                ForEach(HomeTile.allCases) { tile in
                    Toggle(isOn: Binding(
                        get: { settings.isTileVisible(tile) },
                        set: { settings.setTile(tile, visible: $0) }
                    )) {
                        Label(tile.title, systemImage: tile.symbol)
                    }
                }
            } header: {
                Text("표시할 타일")
            } footer: {
                Text("켜 둔 타일 수에 맞춰 노치 폭이 바뀝니다.")
            }
            Section("수치 갱신") {
                Picker("갱신 주기", selection: $settings.statsInterval) {
                    Text("1초").tag(1.0)
                    Text("2초").tag(2.0)
                    Text("5초").tag(5.0)
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

// MARK: - Claude

private struct ClaudePane: View {
    @Environment(AppModel.self) private var model
    @State private var copied = false

    private var installCommand: String {
        // 앱 번들이 저장소의 build 폴더 안에 있을 때 저장소 경로를 찾아 쓴다.
        let bundle = Bundle.main.bundleURL.path
        if let range = bundle.range(of: "/build/") {
            return String(bundle[..<range.lowerBound]) + "/scripts/install-claude-statusline.sh"
        }
        return "scripts/install-claude-statusline.sh"
    }

    var body: some View {
        let claude = model.claude
        Form {
            Section("상태") {
                LabeledContent("연결") {
                    if claude.status == .ready {
                        Label("연결됨", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("연결 필요", systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
                    }
                }
                if let updated = claude.updatedAt {
                    LabeledContent("마지막 갱신") {
                        Text(updated, format: .relative(presentation: .named))
                    }
                }
                if let five = claude.fiveHour?.current(at: .now) {
                    LabeledContent("5시간 사용") { Text("\(Int(five.usedPercent.rounded()))%").monospacedDigit() }
                }
                if let week = claude.sevenDay?.current(at: .now) {
                    LabeledContent("주간 사용") { Text("\(Int(week.usedPercent.rounded()))%").monospacedDigit() }
                }
            }
            Section {
                Text("Claude Code 상태 표시줄이 받는 요금제 사용률(Pro·Max)을 Notchly가 읽습니다. 아래 명령을 터미널에서 한 번 실행하면 연결되고, 이후 터미널에서 Claude Code를 쓸 때마다 값이 갱신됩니다.")
                    .foregroundStyle(.secondary)
                HStack {
                    Text(installCommand)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(2)
                    Spacer()
                    Button(copied ? "복사됨" : "복사") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(installCommand, forType: .string)
                        copied = true
                    }
                }
                Button("한도 파일 Finder에서 보기") {
                    NSWorkspace.shared.activateFileViewerSelecting([ClaudeLimitsStore.fileURL])
                }
                .disabled(claude.status != .ready)
            } header: {
                Text("연결 방법")
            }
        }
        .onAppear { claude.reload() }
    }
}

// MARK: - 클립보드·트레이

private struct ClipboardPane: View {
    @Environment(AppModel.self) private var model
    @State private var confirmClipboard = false
    @State private var confirmTray = false

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section("클립보드") {
                Toggle("복사한 내용 기록", isOn: $settings.clipboardEnabled)
                Picker("보관 개수", selection: $settings.clipboardLimit) {
                    Text("20개").tag(20)
                    Text("40개").tag(40)
                    Text("100개").tag(100)
                }
                .onChange(of: settings.clipboardLimit) { _, _ in model.clipboard.trimToLimit() }
                LabeledContent("저장된 항목", value: "\(model.clipboard.entries.count)개")
                Button("기록 모두 지우기", role: .destructive) { confirmClipboard = true }
                    .disabled(model.clipboard.entries.isEmpty)
            }
            Section {
                LabeledContent("보관 중인 파일", value: "\(model.tray.items.count)개")
                Button("트레이 비우기", role: .destructive) { confirmTray = true }
                    .disabled(model.tray.items.isEmpty)
            } header: {
                Text("파일 트레이")
            } footer: {
                Text("트레이는 파일 위치만 기억합니다. 비워도 원본 파일은 지워지지 않습니다.")
            }
        }
        .confirmationDialog("클립보드 기록을 모두 지울까요?", isPresented: $confirmClipboard) {
            Button("모두 지우기", role: .destructive) { model.clipboard.removeAll() }
        } message: {
            Text("저장된 텍스트와 이미지 기록이 삭제되며 되돌릴 수 없습니다.")
        }
        .confirmationDialog("트레이를 비울까요?", isPresented: $confirmTray) {
            Button("비우기", role: .destructive) { model.tray.removeAll() }
        }
    }
}

// MARK: - 정보

private struct AboutPane: View {
    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "rectangle.topthird.inset.filled")
                        .font(.system(size: 30))
                        .foregroundStyle(.white)
                        .frame(width: 56, height: 56)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(.black))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Notchly").font(.title2.weight(.semibold))
                        Text("버전 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                Link("GitHub 저장소", destination: URL(string: "https://github.com/h-wo9/Notchly")!)
            }
            Section {
                Button("Notchly 종료", role: .destructive) { NSApp.terminate(nil) }
            }
        }
    }
}
