import AppKit
import DeskCore

public enum AppLaunchError: Error {
    case notInstalled(bundleID: String)
    /// The browser opened, but its menu does not list the profile.
    case profileMissing(String)
}

@MainActor
public enum AppLauncher {
    private static let noStartupWindow = "--no-startup-window"
    private static let menuWait = Duration.seconds(10)
    private static let menuPoll = Duration.milliseconds(200)

    /// Opens an app, or a new window if it is already running without one.
    public static func open(_ item: TaskbarItemID) async throws {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.bundleID) else {
            throw AppLaunchError.notInstalled(bundleID: item.bundleID)
        }
        let configuration = NSWorkspace.OpenConfiguration()
        // A browser that starts would also open the profile used last.
        if item.profile != nil { configuration.arguments = [noStartupWindow] }
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
        guard let profile = item.profile else { return }
        try await openProfile(profile, pid: app.processIdentifier)
    }

    /// Opens a window without activating a running browser, which would show the desktop of a window it already has.
    public static func openWindow(_ item: TaskbarItemID) async throws {
        guard let profile = item.profile,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: item.bundleID).first else {
            return try await open(item)
        }
        NSApp.yieldActivation(to: app)
        try await openProfile(profile, pid: app.processIdentifier)
    }

    private static func openProfile(_ profile: String, pid: pid_t) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + menuWait
        while clock.now < deadline {
            if let entry = profileEntry(profile, pid: pid) {
                AXUIElementPerformAction(entry.raw, kAXPressAction as CFString)
                return
            }
            try await Task.sleep(for: menuPoll)
        }
        throw AppLaunchError.profileMissing(profile)
    }

    private static func profileEntry(_ profile: String, pid: pid_t) -> AccessibilityElement? {
        profileMenu(pid: pid)?.children.first { $0.value(kAXTitleAttribute) == profile }
    }

    /// The browser's Profiles menu lists every profile, open or not.
    private static func profileMenu(pid: pid_t) -> AccessibilityElement? {
        AccessibilityElement.app(pid).element(kAXMenuBarAttribute)?.children
            .first { $0.value(kAXTitleAttribute) == "Profiles" }?.children.first
    }
}
