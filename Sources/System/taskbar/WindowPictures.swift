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

    public func keepOnly(_ ids: Set<WindowID>) {
        last = last.filter { ids.contains($0.key) }
    }

    private func capture(_ id: WindowID) async -> CGImage? {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false),
              let window = content.windows.first(where: { $0.windowID == id.number }), window.frame.width > 0 else { return nil }
        let scale = min(Self.largest.width / window.frame.width, Self.largest.height / window.frame.height, 1)
        let settings = SCStreamConfiguration()
        settings.width = Int(window.frame.width * scale)
        settings.height = Int(window.frame.height * scale)
        settings.showsCursor = false
        settings.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: settings
        )
    }
}
