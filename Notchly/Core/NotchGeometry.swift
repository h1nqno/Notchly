import AppKit

/// 노치(또는 노치가 없는 화면의 가상 노치) 크기와 탭별 열린 크기.
enum NotchGeometry {
    /// 열린 노치 아래에 떠 있는 메뉴.
    static let menuGap: CGFloat = 8
    static let menuHeight: CGFloat = 36

    /// 탭마다 내용에 맞는 크기로 노치가 늘었다 줄었다 한다.
    static func openSize(for tab: NotchTab) -> CGSize {
        switch tab {
        case .home: CGSize(width: 760, height: 184)
        case .media: CGSize(width: 720, height: 196)
        case .tray: CGSize(width: 560, height: 178)
        case .clipboard: CGSize(width: 680, height: 178)
        case .focus: CGSize(width: 1012, height: 186)
        case .shortcuts: CGSize(width: 600, height: 170)
        }
    }

    /// 가장 큰 탭과 메뉴, 그림자·애니메이션 여유를 담는 창 크기.
    static var windowSize: CGSize {
        let sizes = NotchTab.allCases.map(openSize(for:))
        let width = sizes.map(\.width).max() ?? 780
        let height = sizes.map(\.height).max() ?? 196
        return CGSize(width: width + 80, height: height + menuGap + menuHeight + 40)
    }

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
