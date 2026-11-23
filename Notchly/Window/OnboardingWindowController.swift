import AppKit
import SwiftUI

/// 초기 설정 창. 처음 실행할 때 한 번 뜨고, 설정 → 일반에서 다시 열 수 있다.
@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    static let shared = OnboardingWindowController()
    private static let completedKey = "onboarding.completed"

    private var window: NSWindow?

    static var isCompleted: Bool { UserDefaults.standard.bool(forKey: completedKey) }

    func showIfNeeded() {
        guard !Self.isCompleted else { return }
        show()
    }

    func show() {
        if window == nil {
            let view = OnboardingView { [weak self] in self?.finish() }
            let window = NSWindow(contentViewController: NSHostingController(rootView: view))
            window.title = "Notchly 초기 설정"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.delegate = self
            // Dock 아이콘이 없는 앱이라 권한 창·다른 앱이 앞으로 나오면 뒤로 숨어 버린다.
            // 일반 창보다 위에 띄워 둔다(macOS 권한 창은 이보다 위에 뜬다).
            window.level = .floating
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    /// 권한 요청이 끝난 뒤 다시 앞으로 가져온다.
    func bringToFront() {
        guard let window else { return }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func finish() {
        window?.close()
    }

    /// "시작하기"로 끝내든 닫기 버튼으로 닫든 마친 것으로 보고, 미뤄 둔 기능을 시작한다.
    func windowWillClose(_ notification: Notification) {
        UserDefaults.standard.set(true, forKey: Self.completedKey)
        AppModel.shared.startPermissionedServices()
        window = nil
    }
}
