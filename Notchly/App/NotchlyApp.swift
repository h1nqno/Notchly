import SwiftUI

@main
struct NotchlyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // 메뉴 막대 아이콘 없이 노치만 쓴다. 설정과 종료는 노치 우클릭 메뉴에서 연다.
        // SwiftUI 앱은 장면이 하나 이상 필요해서 빈 설정 장면을 둔다(실제 설정 창은 SettingsWindowController).
        Settings { EmptyView() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            let model = AppModel.shared
            // 권한 요청 등으로 시작이 늦어지더라도 노치는 먼저 보이도록 창부터 만든다.
            windowController = NotchWindowController(model: model)
            DispatchQueue.main.async {
                model.start()
                // 처음 실행이면 권한·Claude Code 연결을 위한 초기 설정을 띄운다.
                OnboardingWindowController.shared.showIfNeeded()
            }
        }
    }

    /// 덮어도 계속 실행이 켜진 채로 끝나면 맥이 잠들지 않으므로 반드시 되돌린다.
    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppModel.shared.keepAwake.stop() }
    }

    /// Finder나 Spotlight에서 이미 실행 중인 앱을 다시 열면 설정 창을 띄운다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { SettingsWindowController.shared.show() }
        return false
    }
}
