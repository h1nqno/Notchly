import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, appearance, tabs, activities, home, media, timer, shortcuts, claude, clipboard, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "일반"
        case .appearance: "외형"
        case .tabs: "탭"
        case .activities: "라이브 액티비티·알림"
        case .home: "홈"
        case .media: "미디어"
        case .timer: "집중"
        case .shortcuts: "단축어"
        case .claude: "Claude"
        case .clipboard: "클립보드·트레이"
        case .about: "정보"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape.fill"
        case .appearance: "paintbrush.fill"
        case .tabs: "rectangle.split.3x1.fill"
        case .activities: "bell.badge.fill"
        case .home: "gauge.with.dots.needle.67percent"
        case .media: "play.circle.fill"
        case .timer: "timer"
        case .shortcuts: "square.stack.3d.up.fill"
        case .claude: "sparkle"
        case .clipboard: "doc.on.clipboard.fill"
        case .about: "info.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .appearance: .pink
        case .tabs: .blue
        case .activities: .red
        case .home: .green
        case .media: .teal
        case .timer: .orange
        case .shortcuts: .indigo
        case .claude: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .clipboard: .purple
        case .about: .secondary
        }
    }
}

/// 설정 창에서 보여 줄 항목(다른 곳에서 특정 항목을 바로 열 때 쓴다).
@MainActor
@Observable
final class SettingsRouter {
    static let shared = SettingsRouter()
    var pane: SettingsPane = .general
}

struct SettingsView: View {
    @Bindable private var router = SettingsRouter.shared

    private var pane: SettingsPane { router.pane }

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $router.pane) { pane in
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
                case .appearance: AppearancePane()
                case .tabs: TabsPane()
                case .activities: ActivitiesPane()
                case .home: HomePane()
                case .media: MediaPane()
                case .timer: TimerPane()
                case .shortcuts: ShortcutsPane()
                case .claude: ClaudePane()
                case .clipboard: ClipboardPane()
                case .about: AboutPane()
                }
            }
            .formStyle(.grouped)
            .modifier(HiddenToolbarTitle())
            // 제목은 툴바 항목(유리 캡슐 배경이 붙음) 대신 오른쪽 내용 영역 가운데,
            // 신호등 버튼과 같은 높이에 직접 그린다.
            .overlay(alignment: .top) {
                Text(pane.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
        }
        .frame(minWidth: 680, minHeight: 460)
    }
}

/// 기본 제목(왼쪽)을 숨긴다.
private struct HiddenToolbarTitle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbar(removing: .title)
        } else {
            content.navigationTitle("")
        }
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
                LabeledContent("초기 설정") {
                    Button("다시 열기") { OnboardingWindowController.shared.show() }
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
            Section {
                Toggle("전체 화면 앱에서는 노치 숨기기", isOn: $settings.hideInFullscreen)
            } header: {
                Text("화면")
            } footer: {
                Text("영상이나 게임을 전체 화면으로 볼 때 노치가 가리지 않게 합니다.")
            }
            Section("피드백") {
                Toggle("햅틱 피드백", isOn: $settings.haptics)
            }
        }
    }
}

// MARK: - 외형

private struct AppearancePane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                Picker("테마", selection: $settings.theme) {
                    Text("검정").tag("black")
                    Text("유리").tag("glass")
                }
                .pickerStyle(.segmented)
                Toggle("그림자", isOn: $settings.shadowEnabled)
            } header: {
                Text("열린 노치")
            } footer: {
                Text("유리 테마는 뒤 화면이 흐리게 비칩니다. 닫힌 노치는 실제 노치와 이어지도록 항상 검정입니다.")
            }
            Section("크기") {
                LabeledContent("열린 노치 모서리") {
                    HStack {
                        Slider(value: $settings.openCornerRadius, in: 12...40, step: 1)
                            .frame(width: 180)
                        Text("\(Int(settings.openCornerRadius))")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                }
                LabeledContent("닫힌 노치 폭 보정") {
                    HStack {
                        Slider(value: $settings.notchWidthAdjust, in: -30...60, step: 1)
                            .frame(width: 180)
                        Text(String(format: "%+d", Int(settings.notchWidthAdjust)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 36, alignment: .trailing)
                    }
                }
                Button("기본값으로") {
                    settings.openCornerRadius = 26
                    settings.notchWidthAdjust = 0
                    settings.theme = "black"
                    settings.shadowEnabled = true
                }
            }
        }
    }
}

// MARK: - 미디어

private struct MediaPane: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var results: [WeatherStore.City] = []
    @State private var searching = false
    @State private var searched = false

    var body: some View {
        let settings = model.settings
        Form {
            Section {
                ForEach(MediaCard.allCases) { card in
                    Toggle(isOn: Binding(
                        get: { settings.isMediaCardVisible(card) },
                        set: { settings.setMediaCard(card, visible: $0) }
                    )) {
                        Label(card.title, systemImage: card.symbol)
                    }
                }
            } header: {
                Text("표시할 카드")
            } footer: {
                Text("켜 둔 카드 수에 맞춰 노치 폭이 바뀝니다.")
            }

            Section {
                LabeledContent("현재 도시", value: settings.weatherCity)
                HStack {
                    // 그룹 양식에서는 제목이 왼쪽 라벨로 빠져 입력칸이 작아지므로 라벨 없이 넓게 쓴다.
                    TextField("", text: $query, prompt: Text("도시 이름 (예: 부산, Tokyo)"))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: .infinity)
                        .onSubmit(search)
                    // 한글은 조합 중인 글자가 입력값에 늦게 들어가므로 버튼은 항상 켜 두고 누를 때 확인한다.
                    Button("검색", action: search)
                        .keyboardShortcut(.defaultAction)
                        .disabled(searching)
                }
                if searching {
                    ProgressView().controlSize(.small)
                } else if searched && results.isEmpty {
                    Text("검색 결과가 없어요").foregroundStyle(.secondary)
                }
                ForEach(results) { city in
                    Button { select(city) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(city.name)
                                if !city.region.isEmpty {
                                    Text(city.region).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "plus.circle")
                                .foregroundStyle(.blue)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("날씨 도시")
            } footer: {
                Text("도시 검색과 날씨는 Open-Meteo에서 받아 옵니다. 위치 권한은 쓰지 않습니다.")
            }
        }
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, !searching else { return }
        searching = true
        Task {
            let found = await WeatherStore.search(text)
            results = found
            searching = false
            searched = true
        }
    }

    private func select(_ city: WeatherStore.City) {
        let settings = model.settings
        settings.weatherCity = city.name
        settings.weatherLatitude = city.latitude
        settings.weatherLongitude = city.longitude
        model.weather.refresh()
        results = []
        query = ""
        searched = false
    }
}

// MARK: - 타이머

private struct TimerPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var settings = model.settings
        Form {
            Section {
                ForEach(FocusCard.allCases) { card in
                    Toggle(isOn: Binding(
                        get: { settings.isFocusCardVisible(card) },
                        set: { settings.setFocusCard(card, visible: $0) }
                    )) {
                        Label(card.title, systemImage: card.symbol)
                    }
                }
            } header: {
                Text("표시할 카드")
            } footer: {
                Text("켜 둔 카드 수에 맞춰 노치 폭이 바뀝니다. 진행 중인 타이머는 카드를 꺼도 계속 돌고, 노치 옆에 남은 시간이 보입니다.")
            }
            Section {
                Picker("알람 소리", selection: $settings.alarmSound) {
                    ForEach(TimersStore.sounds, id: \.self) { Text($0).tag($0) }
                }
                Stepper("반복 \(settings.alarmRepeat)번", value: $settings.alarmRepeat, in: 1...10)
                Button("미리 듣기") { model.timers.playAlarm() }
            } header: {
                Text("타이머가 끝나면")
            } footer: {
                Text("집중 탭에서 시간을 맞추고 시작하면 타이머가 여러 개 동시에 돌아갑니다.")
            }
            Section {
                LabeledContent("잠자기 제어 권한") {
                    HStack(spacing: 8) {
                        if model.keepAwake.isPermissionGranted {
                            Label("허용됨", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            Button("제거") { Task { await model.keepAwake.removePermission() } }
                        } else {
                            Button("허용") { Task { await model.keepAwake.requestPermission() } }
                        }
                    }
                    .disabled(model.keepAwake.isAuthorizing)
                }
            } header: {
                Text("덮어도 계속 실행")
            } footer: {
                Text("집중 탭에서 실행하면 맥북을 덮어도 화면만 꺼지고 작업은 계속됩니다. 권한은 pmset의 잠자기 켜기·끄기 명령 하나에만 쓰고, 없으면 도중에 잠들 수 있습니다. 배터리가 \(KeepAwakeStore.batteryFloor)% 이하로 떨어지거나 Notchly를 종료하면 꺼집니다. 켜 둔 채 가방에 넣으면 뜨거워질 수 있습니다.")
            }
        }
    }
}

// MARK: - 단축어

private struct ShortcutsPane: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let settings = model.settings
        let store = model.shortcuts
        Form {
            Section {
                if store.isLoading && store.all.isEmpty {
                    ProgressView().controlSize(.small)
                } else if store.all.isEmpty {
                    Text("단축어 앱에 만든 단축어가 없어요")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.all, id: \.self) { name in
                        Toggle(name, isOn: Binding(
                            get: { settings.pinnedShortcuts.contains(name) },
                            set: { pinned in
                                if pinned {
                                    if !settings.pinnedShortcuts.contains(name) { settings.pinnedShortcuts.append(name) }
                                } else {
                                    settings.pinnedShortcuts.removeAll { $0 == name }
                                }
                            }
                        ))
                    }
                }
            } header: {
                HStack {
                    Text("단축어 탭에 고정")
                    Spacer()
                    Button("새로고침") { store.reload() }
                        .buttonStyle(.link)
                        .font(.caption)
                }
            } footer: {
                Text("고정한 순서대로 노치의 단축어 탭에 버튼이 생깁니다.")
            }
        }
        .onAppear { store.reload() }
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
                Toggle(isOn: $settings.realVisualizer) { Label("이퀄라이저가 실제 소리에 반응", systemImage: "waveform") }
                    .padding(.leading, 20)
                    .disabled(!settings.activityMedia)
                Toggle(isOn: $settings.activityTimer) { Label("타이머 진행 중", systemImage: "timer") }
                Toggle(isOn: $settings.downloadsActivity) { Label("다운로드 진행 중", systemImage: "arrow.down.circle") }
            } header: {
                Text("닫힌 노치 양옆에 계속 표시")
            } footer: {
                Text("실제 소리 반응은 처음 쓸 때 macOS가 \u{201C}시스템 오디오 녹음\u{201D} 권한을 묻습니다. 허용하지 않으면 장식용 애니메이션으로 움직입니다.")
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
    @State private var hooksConnected = ClaudeIntegration.hooksConnected
    @State private var statusLine = ClaudeIntegration.statusLineState
    @State private var error: String?

    var body: some View {
        @Bindable var settings = model.settings
        let claude = model.claude
        Form {
            Section("사용량") {
                LabeledContent("연결") {
                    if claude.status == .ready {
                        Label("연결됨", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Label("연결 필요", systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
                    }
                }
                if let updated = claude.updatedAt(of: []) {
                    LabeledContent("마지막 갱신") {
                        Text(updated, format: .relative(presentation: .named))
                    }
                }
                ForEach([ClaudeLimit.fiveHour, .fable, .sevenDay], id: \.self) { limit in
                    if let window = claude.window(limit)?.current(at: .now) {
                        LabeledContent("\(limit.title) 사용") { Text("\(Int(window.usedPercent.rounded()))%").monospacedDigit() }
                    }
                }
                Picker(selection: $settings.claudeHomeLimit) {
                    Text(ClaudeLimit.fiveHour.title).tag(ClaudeLimit.fiveHour)
                    Text(ClaudeLimit.fable.title).tag(ClaudeLimit.fable)
                } label: {
                    Text("홈에 표시할 한도")
                    Text("주간 한도와 함께 보여요. 고른 한도가 요금제에 없으면 다른 쪽을 대신 보여줘요.")
                }
                .pickerStyle(.segmented)
                LabeledContent("상태 표시줄") {
                    connectButton(connected: statusLine == .connected) {
                        try ClaudeIntegration.connectStatusLine(force: true)
                    }
                }
                Text(statusLineNote)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("작업 중·확인 필요 상태를 노치 옆에 표시", isOn: $settings.claudeStatus)
                Toggle("작업이 끝나면 노치에 알림", isOn: $settings.claudeDoneAlert)
                Toggle("알림 소리", isOn: $settings.claudeDoneSound)
                    .disabled(!settings.claudeDoneAlert)
                LabeledContent("훅") {
                    connectButton(connected: hooksConnected) { try ClaudeIntegration.connectHooks() }
                }
                Text("Claude Code 훅(요청 시작·권한 확인·도구 실행·응답 완료·세션 종료)으로 상태를 받습니다. 연결한 뒤 Claude Code 세션을 새로 시작하세요.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if !ClaudeIntegration.jqAvailable {
                    Label("이 Mac에는 jq가 없어요. 터미널에서 brew install jq 를 실행한 뒤 연결하세요.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
                if let error {
                    Label(error, systemImage: "xmark.octagon.fill").foregroundStyle(.red)
                }
            } header: {
                Text("작업 상태·완료 알림")
            }
        }
        .onAppear { claude.reload() }
        .task { await claude.refreshUsage() }
    }

    private var statusLineNote: String {
        if case let .other(command) = statusLine {
            return "다른 상태 표시줄(\((command as NSString).lastPathComponent))을 쓰고 있어요. 연결하면 Notchly 상태 표시줄로 바뀌어요."
        }
        return "홈을 열면 설치된 Claude Code로 사용률을 조회해요(5분에 한 번, 사용량은 쓰지 않아요). 상태 표시줄을 연결하면 터미널에서 Claude Code를 쓸 때마다 5시간·주간 값이 바로 갱신돼요."
    }

    @ViewBuilder
    private func connectButton(connected: Bool, action: @escaping () throws -> Void) -> some View {
        HStack(spacing: 8) {
            if connected {
                Label("연결됨", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
            Button(connected ? "다시 연결" : "연결") {
                do {
                    try action()
                    error = nil
                } catch {
                    self.error = error.localizedDescription
                }
                hooksConnected = ClaudeIntegration.hooksConnected
                statusLine = ClaudeIntegration.statusLineState
            }
            .disabled(!ClaudeIntegration.jqAvailable)
        }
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
                    // 앱 아이콘을 그대로 쓴다(Assets.xcassets/AppIcon).
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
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
