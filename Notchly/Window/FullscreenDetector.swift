import AppKit

/// 노치가 있는 화면에서 맨 앞 앱이 전체 화면인지 판단한다.
/// 맨 앞 앱의 일반 창(레이어 0) 중 화면 전체를 덮는 창이 있으면 전체 화면으로 본다.
/// (창 위치·크기만 읽으므로 화면 기록 권한은 필요 없다.)
enum FullscreenDetector {
    static func isFullscreen(on screen: NSScreen) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication,
              front.bundleIdentifier != Bundle.main.bundleIdentifier,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            return false
        }
        let displayBounds = CGDisplayBounds(number)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for window in windows {
            guard (window[kCGWindowOwnerPID as String] as? Int32) == front.processIdentifier,
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let boundsDict = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict) else { continue }
            if abs(bounds.minX - displayBounds.minX) < 1, abs(bounds.minY - displayBounds.minY) < 1,
               abs(bounds.width - displayBounds.width) < 1, abs(bounds.height - displayBounds.height) < 1 {
                return true
            }
        }
        return false
    }
}
