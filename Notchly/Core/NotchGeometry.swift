import AppKit

/// 노치(또는 노치가 없는 화면의 가상 노치) 크기와 열린 상태의 크기 상수.
enum NotchGeometry {
    static let openSize = CGSize(width: 640, height: 236)
    /// 열린 패널과 그림자·애니메이션 여유를 담을 창 크기.
    static let windowSize = CGSize(width: openSize.width + 80, height: openSize.height + 40)

    static let closedTopRadius: CGFloat = 6
    static let closedBottomRadius: CGFloat = 10
    static let openTopRadius: CGFloat = 14
    static let openBottomRadius: CGFloat = 26

    /// 노치가 있는 내장 화면을 우선 사용하고, 없으면 주 화면을 쓴다.
    static var preferredScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    static func notchSize(for screen: NSScreen) -> CGSize {
        if screen.safeAreaInsets.top > 0,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let width = screen.frame.width - left.width - right.width
            return CGSize(width: width, height: screen.safeAreaInsets.top)
        }
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        return CGSize(width: 190, height: max(menuBarHeight, 24))
    }
}
