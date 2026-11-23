import AppKit
import CoreBluetooth
import EventKit

/// 초기 설정에서 권한 상태를 보여 주고 요청한다.
@MainActor
@Observable
final class PermissionsCenter: NSObject, CBCentralManagerDelegate {
    enum Status: Equatable {
        case granted
        case denied
        case notDetermined
        /// 대상 앱이 실행 중이 아니라 확인할 수 없음(음악 앱 제어).
        case unavailable(String)
        /// 상태를 직접 확인할 방법이 없어 요청만 했음(시스템 오디오).
        case requested
    }

    enum Item: String, CaseIterable, Identifiable {
        case calendar, bluetooth, downloads, music, spotify, audio
        var id: String { rawValue }

        var title: String {
            switch self {
            case .calendar: "캘린더"
            case .bluetooth: "블루투스"
            case .downloads: "다운로드 폴더"
            case .music: "Apple Music 제어"
            case .spotify: "Spotify 제어"
            case .audio: "시스템 오디오"
            }
        }

        var detail: String {
            switch self {
            case .calendar: "일정을 보여 주고 노치에서 일정을 추가해요"
            case .bluetooth: "AirPods 연결과 배터리를 보여 줘요"
            case .downloads: "받는 중인 파일의 진행률을 보여 줘요"
            case .music: "재생 중인 곡을 보여 주고 재생을 제어해요"
            case .spotify: "재생 중인 곡을 보여 주고 재생을 제어해요"
            case .audio: "이퀄라이저가 실제 소리에 반응해요(분석만 하고 저장하지 않아요)"
            }
        }

        var symbol: String {
            switch self {
            case .calendar: "calendar"
            case .bluetooth: "airpods"
            case .downloads: "arrow.down.circle"
            case .music: "music.note"
            case .spotify: "music.note.list"
            case .audio: "waveform"
            }
        }

        /// 거부했을 때 여는 시스템 설정 위치.
        var settingsURL: URL? {
            let anchor = switch self {
            case .calendar: "Privacy_Calendars"
            case .bluetooth: "Privacy_Bluetooth"
            case .downloads: "Privacy_FilesAndFolders"
            case .music, .spotify: "Privacy_Automation"
            // "화면 및 시스템 오디오 녹음" 화면(아래쪽에 "시스템 오디오 녹음만" 목록이 있다)
            case .audio: "Privacy_ScreenCapture"
            }
            return URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)")
        }
    }

    private(set) var statuses: [Item: Status] = [:]
    @ObservationIgnored private var bluetoothManager: CBCentralManager?

    func refresh() {
        statuses[.calendar] = calendarStatus()
        statuses[.bluetooth] = bluetoothStatus()
        statuses[.downloads] = statuses[.downloads] ?? .notDetermined
        statuses[.music] = automationStatus("com.apple.Music", appName: "Music", ask: false)
        statuses[.spotify] = automationStatus("com.spotify.client", appName: "Spotify", ask: false)
        statuses[.audio] = UserDefaults.standard.bool(forKey: "onboarding.audioRequested") ? .requested : .notDetermined
    }

    func request(_ item: Item) {
        switch item {
        case .calendar:
            EKEventStore().requestFullAccessToEvents { [weak self] _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.refresh(); self?.returnToOnboarding() } }
            }
        case .bluetooth:
            // 권한 창이 비동기로 뜨고 결과는 centralManagerDidUpdateState로 온다.
            bluetoothManager = CBCentralManager(delegate: self, queue: .main)
        case .downloads:
            let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                // 처음 읽을 때 macOS가 권한을 묻는다.
                let granted = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) != nil
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        self?.statuses[.downloads] = granted ? .granted : .denied
                        self?.returnToOnboarding()
                    }
                }
            }
        case .music:
            requestAutomation(.music, bundleID: "com.apple.Music", appName: "Music")
        case .spotify:
            requestAutomation(.spotify, bundleID: "com.spotify.client", appName: "Spotify")
        case .audio:
            // 상태를 확인하는 공개 방법이 없어, 잠깐 캡처를 시작해 권한 창을 띄운다.
            let spectrum = AudioSpectrum()
            spectrum.start()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                MainActor.assumeIsolated {
                    spectrum.stop()
                    self.returnToOnboarding()
                }
            }
            UserDefaults.standard.set(true, forKey: "onboarding.audioRequested")
            statuses[.audio] = .requested
        }
    }

    func openSettings(for item: Item) {
        if let url = item.settingsURL { NSWorkspace.shared.open(url) }
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            self.statuses[.bluetooth] = self.bluetoothStatus()
            if CBManager.authorization != .notDetermined { self.returnToOnboarding() }
        }
    }

    /// 권한 창이나 대상 앱이 앞으로 나왔다가 닫히면 초기 설정 창을 다시 앞으로 가져온다.
    private func returnToOnboarding() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            MainActor.assumeIsolated { OnboardingWindowController.shared.bringToFront() }
        }
    }

    // MARK: 상태 읽기

    private func calendarStatus() -> Status {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    private func bluetoothStatus() -> Status {
        switch CBManager.authorization {
        case .allowedAlways: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    private func requestAutomation(_ item: Item, bundleID: String, appName: String) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let status = Self.automationPermission(bundleID: bundleID, ask: true)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.statuses[item] = Self.mapAutomation(status, appName: appName)
                    self?.returnToOnboarding()
                }
            }
        }
    }

    private func automationStatus(_ bundleID: String, appName: String, ask: Bool) -> Status {
        Self.mapAutomation(Self.automationPermission(bundleID: bundleID, ask: ask), appName: appName)
    }

    nonisolated private static func automationPermission(bundleID: String, ask: Bool) -> OSStatus {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, ask)
    }

    nonisolated private static func mapAutomation(_ status: OSStatus, appName: String) -> Status {
        switch status {
        case noErr: .granted
        case OSStatus(errAEEventNotPermitted): .denied
        case OSStatus(procNotFound): .unavailable("\(appName) 앱을 실행한 뒤 다시 눌러 주세요")
        default: .notDetermined
        }
    }
}
