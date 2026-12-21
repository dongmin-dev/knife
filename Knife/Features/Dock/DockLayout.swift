import AppKit

struct DockLayout: Equatable {
    let display: CGDirectDisplayID
    let frame: CGRect
    let visibleFrame: CGRect
    let safeBottom: CGFloat
    let autoHide: Bool
    let edge: String
    let tileSize: CGFloat

    private var bottom: CGFloat { visibleFrame.minY - frame.minY }

    private var supportsRepair: Bool {
        autoHide && edge == "bottom" && safeBottom < 1
            && (18...85).contains(frame.maxY - visibleFrame.maxY)
            && abs(frame.width - visibleFrame.width) < 2 && visibleFrame.width >= 600
    }

    var hasGap: Bool {
        supportsRepair && bottom >= max(25, min(36, tileSize))
            && bottom <= min(max(tileSize, 16), 128) + 32
    }

    func recovered(from previous: Self) -> Bool {
        previous.hasGap && supportsRepair && display == previous.display && frame == previous.frame
            && tileSize == previous.tileSize && (0...2).contains(bottom)
            && abs(visibleFrame.maxY - previous.visibleFrame.maxY) < 1
    }

    @MainActor
    static func current() -> [Self] {
        let dock = "com.apple.dock" as CFString
        guard CFPreferencesCopyAppValue("autohide" as CFString, dock) as? Bool == true else { return [] }
        let edge = CFPreferencesCopyAppValue("orientation" as CFString, dock) as? String ?? "bottom"
        let tile = CFPreferencesCopyAppValue("tilesize" as CFString, dock) as? Double ?? 64
        return NSScreen.screens.compactMap { screen in
            guard let id = screen.deviceDescription[.init("NSScreenNumber")] as? CGDirectDisplayID else { return nil }
            return Self(
                display: id, frame: screen.frame, visibleFrame: screen.visibleFrame,
                safeBottom: screen.safeAreaInsets.bottom, autoHide: true, edge: edge, tileSize: tile
            )
        }
    }

    @MainActor
    static func systemIsBusy() -> Bool {
        guard NSEvent.pressedMouseButtons == 0,
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return true }

        let owners = Set(
            ["com.apple.WindowManager", "com.apple.dock"].flatMap {
                NSRunningApplication.runningApplications(withBundleIdentifier: $0).map(\.processIdentifier)
            })
        guard !owners.isEmpty else { return true }
        return windows.contains { window in
            guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, owners.contains(pid),
                let layer = window[kCGWindowLayer as String] as? Int, [14, 19, 20].contains(layer),
                let bounds = window[kCGWindowBounds as String] as? [String: Double]
            else { return false }
            return bounds["Width", default: 0] > 500 && bounds["Height", default: 0] > 90
        }
    }
}
