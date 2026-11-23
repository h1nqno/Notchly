import AppKit
import SwiftUI

/// 노치 창을 화면 상단 가운데에 배치하고, 마우스 위치에 따라 열기/닫기와 클릭 통과를 관리한다.
@MainActor
final class NotchWindowController {
    private let model: AppModel
    private let panel: NotchPanel
    private var screen: NSScreen?

    private var monitors: [Any] = []
    private var pollTimer: Timer?
    private var openWork: DispatchWorkItem?
    private var closeWork: DispatchWorkItem?
    private var fullscreenTimer: Timer?
    /// 전체 화면 앱 때문에 노치를 숨긴 상태.
    private var hiddenForFullscreen = false

    init(model: AppModel) {
        self.model = model
        panel = NotchPanel(contentRect: NSRect(origin: .zero, size: NotchGeometry.windowSize))

        let host = NSHostingView(rootView: NotchRootView().environment(model))
        host.frame = NSRect(origin: .zero, size: NotchGeometry.windowSize)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        reposition()
        panel.orderFrontRegardless()
        model.onCollapse = { [weak self] in self?.redrawAfterAnimation() }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.reposition() }
        }

        let handler: (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMouse() }
        }
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: handler) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { event in
            handler(event)
            return event
        }) {
            monitors.append(local)
        }
        // 노치 우클릭 메뉴.
        if let rightClick = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown, handler: { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, !self.hiddenForFullscreen, event.window === self.panel, self.isInsideNotch() else { return event }
                // 열린 탭의 항목(트레이 파일, 클립보드 기록, 할 일)에는 각자의 메뉴가 있으므로 그대로 넘긴다.
                if self.isOverItemContent() { return event }
                self.showContextMenu(for: event)
                return nil
            }
        }) {
            monitors.append(rightClick)
        }
        // 항목 메뉴(SwiftUI contextMenu)가 떠 있는 동안에는 노치가 닫히지 않게 한다.
        NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.model.state == .open else { return }
                self.cancel(&self.closeWork)
                self.model.isMenuOpen = true
            }
        }
        NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.model.isMenuOpen = false
                self?.updateMouse()
            }
        }
        // 전체 화면 앱이 앞에 오면 노치를 숨긴다.
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didActivateApplicationNotification] {
            workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    // 공간 전환 애니메이션이 끝난 뒤에 확인한다.
                    self?.updateFullscreen()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                        MainActor.assumeIsolated { self?.updateFullscreen() }
                    }
                }
            }
        }
        fullscreenTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateFullscreen() }
        }
        // 이벤트가 오지 않는 경우(HUD 크기 변화, 커서 순간 이동 등)를 위한 보조 확인.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMouse() }
        }
    }

    private func updateFullscreen() {
        guard let screen else { return }
        let hide = model.settings.hideInFullscreen && model.state == .closed
            && FullscreenDetector.isFullscreen(on: screen)
        guard hide != hiddenForFullscreen else { return }
        hiddenForFullscreen = hide
        if hide {
            cancel(&openWork)
            panel.ignoresMouseEvents = true
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            panel.animator().alphaValue = hide ? 0 : 1
        }
    }

    private func reposition() {
        guard let screen = NotchGeometry.preferredScreen else { return }
        self.screen = screen
        model.notchSize = NotchGeometry.notchSize(for: screen)
        let size = NotchGeometry.windowSize
        let origin = CGPoint(x: screen.frame.midX - size.width / 2, y: screen.frame.maxY - size.height)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
    }

    /// 지금 노치가 차지하는 화면 영역(전역 좌표).
    private func activeRect() -> CGRect? {
        guard let screen else { return nil }
        let size = model.hitSize
        return CGRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
    }

    /// 열린 노치에서 항목별 메뉴가 있는 탭의 내용 영역 위인지.
    /// 위쪽 제목 줄과 하단 탭 메뉴에서는 노치 메뉴를 띄운다.
    private func isOverItemContent() -> Bool {
        guard model.state == .open, [.tray, .clipboard, .focus].contains(model.tab), let screen else { return false }
        let location = NSEvent.mouseLocation
        let headerBottom = screen.frame.maxY - model.notchSize.height
        let bodyBottom = screen.frame.maxY - model.bodySize.height
        return location.y < headerBottom && location.y > bodyBottom
    }

    private func isInsideNotch() -> Bool {
        guard let rect = activeRect() else { return false }
        return rect.insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation)
    }

    private func showContextMenu(for event: NSEvent) {
        cancel(&openWork)
        cancel(&closeWork)
        model.isMenuOpen = true
        let menu = NotchContextMenu.make(model: model)
        // popUp은 메뉴가 닫힐 때까지 돌아오지 않는다.
        menu.popUp(positioning: nil, at: event.locationInWindow, in: panel.contentView)
        model.isMenuOpen = false
        updateMouse()
    }

    private func updateMouse() {
        guard !hiddenForFullscreen, let rect = activeRect() else { return }
        let location = NSEvent.mouseLocation
        let buttonDown = NSEvent.pressedMouseButtons & 1 != 0

        // 닫힌 상태에서는 노치 바로 아래 몇 픽셀까지, 열린 상태에서는 약간 여유를 둔다.
        let margin: CGFloat = model.state == .open ? 12 : 4
        let inside = rect.insetBy(dx: -margin, dy: -margin).contains(location)

        panel.ignoresMouseEvents = !inside

        if inside {
            cancel(&closeWork)
            if model.state == .closed && openWork == nil && !model.isMenuOpen {
                let draggingFiles = buttonDown && Self.dragHasFiles()
                // 버튼을 누른 채 들어온 경우는 파일 드래그일 때만 연다.
                if buttonDown && !draggingFiles { return }
                // '마우스를 올리면 열기'를 끄면 클릭(또는 파일 드래그)으로만 연다.
                if !draggingFiles && !model.settings.openOnHover { return }
                schedule(&openWork, after: draggingFiles ? 0.05 : model.settings.openDelay) { [weak self] in
                    self?.model.open(tab: draggingFiles ? .tray : nil)
                }
            }
        } else {
            cancel(&openWork)
            // 드래그 중이거나 입력 중이면 닫지 않는다(트레이에서 파일을 끌어낼 때 등).
            let editing = model.isEditingText && panel.isKeyWindow
            let pinned = buttonDown || editing || model.isDropTargeted || model.isMenuOpen
            if model.state == .open && !pinned && closeWork == nil {
                schedule(&closeWork, after: model.settings.closeDelay) { [weak self] in
                    self?.model.close()
                }
            }
        }
    }

    /// 투명 창은 줄어든 부분이 바로 다시 그려지지 않아 이전 그림이 남을 수 있다.
    /// 닫힘 애니메이션이 끝날 즈음 창 전체를 한 번 다시 그린다.
    private func redrawAfterAnimation() {
        for delay in [0.35, 0.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, let view = self.panel.contentView else { return }
                    view.needsDisplay = true
                    view.layer?.setNeedsDisplay()
                    self.panel.display()
                }
            }
        }
    }

    private static func dragHasFiles() -> Bool {
        NSPasteboard(name: .drag).types?.contains(.fileURL) ?? false
    }

    private func schedule(_ slot: inout DispatchWorkItem?, after delay: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.openWork = nil
                self?.closeWork = nil
                withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { action() }
            }
        }
        slot = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func cancel(_ slot: inout DispatchWorkItem?) {
        slot?.cancel()
        slot = nil
    }
}
