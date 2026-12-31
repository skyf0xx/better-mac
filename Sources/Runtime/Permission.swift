import AppKit
import ApplicationServices

public enum Permission: CaseIterable, Sendable {
    case accessibility
    case fullDiskAccess
    case screenRecording

    public var title: String {
        switch self {
        case .accessibility: "Accessibility"
        case .fullDiskAccess: "Full Disk Access"
        case .screenRecording: "Screen Recording"
        }
    }

    public var isGranted: Bool {
        switch self {
        case .accessibility: AXIsProcessTrusted()
        case .fullDiskAccess: Self.canOpenTrash()
        case .screenRecording: CGPreflightScreenCaptureAccess()
        }
    }

    /// macOS has no call that tells, but it keeps apps without the permission out of the Trash. Trying also adds the app to
    /// the list in System Settings.
    private static func canOpenTrash() -> Bool {
        guard let folder = opendir(URL.homeDirectory.appending(path: ".Trash").path) else { return false }
        closedir(folder)
        return true
    }

    /// Shows the system prompt, which also adds the app to the System Settings list.
    @MainActor
    public func request() {
        switch self {
        case .accessibility:
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .fullDiskAccess:
            _ = isGranted
        case .screenRecording:
            _ = CGRequestScreenCaptureAccess()
        }
    }

    @MainActor
    public func openSettings() {
        let pane = switch self {
        case .accessibility: "Privacy_Accessibility"
        case .fullDiskAccess: "Privacy_AllFiles"
        case .screenRecording: "Privacy_ScreenCapture"
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
