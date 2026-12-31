import DeskCore
import ScreenCaptureKit

/// Takes window previews and remembers the last one of each, for windows that are minimised.
@MainActor
public final class WindowPictures {
    private static let largest = CGSize(width: 480, height: 300)
    private var last: [WindowID: CGImage] = [:]

    /// The one store every feature shares, so a minimised window has the same picture everywhere.
    public static let shared = WindowPictures()

    init() {}

    /// The last picture taken, without waiting for a new one.
    public func remembered(_ id: WindowID) -> CGImage? { last[id] }

    /// Nil without the Screen Recording permission, or for a window that has never been visible.
    public func picture(of id: WindowID, isMinimised: Bool) async -> CGImage? {
        guard CGPreflightScreenCaptureAccess() else { return nil }
        if !isMinimised, let fresh = await capture(id) { last[id] = fresh }
        return last[id]
    }

    /// A window at the screen's own resolution, with where it sits, measured from the top left of the main display.
    /// Nil without the Screen Recording permission.
    public func fullSize(of id: WindowID) async -> (picture: CGImage, frame: CGRect)? {
        guard CGPreflightScreenCaptureAccess(), let window = await window(id) else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: window)
        let scale = CGFloat(filter.pointPixelScale)
        guard let picture = await capture(filter, size: window.frame.size, scale: scale) else { return nil }
        return (picture, window.frame)
    }

    public func keepOnly(_ ids: Set<WindowID>) {
        last = last.filter { ids.contains($0.key) }
    }

    private func capture(_ id: WindowID) async -> CGImage? {
        guard let window = await window(id) else { return nil }
        let scale = min(Self.largest.width / window.frame.width, Self.largest.height / window.frame.height, 1)
        return await capture(SCContentFilter(desktopIndependentWindow: window), size: window.frame.size, scale: scale)
    }

    private func window(_ id: WindowID) async -> SCWindow? {
        let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
        return content?.windows.first { $0.windowID == id.number && $0.frame.width > 0 }
    }

    private func capture(_ filter: SCContentFilter, size: CGSize, scale: CGFloat) async -> CGImage? {
        let settings = SCStreamConfiguration()
        settings.width = Int(size.width * scale)
        settings.height = Int(size.height * scale)
        settings.showsCursor = false
        settings.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: settings)
    }
}
