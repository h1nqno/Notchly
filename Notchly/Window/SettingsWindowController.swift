import AppKit
import SwiftUI

/// 설정 창. 메뉴 막대 아이콘이 없는 앱이라 창을 띄울 때 앱을 앞으로 가져온다.
@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show(pane: SettingsPane? = nil) {
        if let pane { SettingsRouter.shared.pane = pane }
        if window == nil {
            let hosting = NSHostingController(rootView: SettingsView().environment(AppModel.shared))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Notchly 설정"
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.toolbarStyle = .unified
            window.isReleasedWhenClosed = false
            window.setContentSize(NSSize(width: 720, height: 500))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}
