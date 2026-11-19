import SwiftUI

@main
struct NotchlyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Notchly", systemImage: "rectangle.topthird.inset.filled") {
            SettingsMenuView()
                .environment(AppModel.shared)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            let model = AppModel.shared
            // 권한 요청 등으로 시작이 늦어지더라도 노치는 먼저 보이도록 창부터 만든다.
            windowController = NotchWindowController(model: model)
            DispatchQueue.main.async { model.start() }
        }
    }
}
