import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Keeps apps on the desktops the user chose, both now and each time they start.
///
/// macOS can only pin a whole app. The desktops of browser profiles are saved here and used when the taskbar opens one.
@MainActor
final class DesktopPins {
    /// Desktop identifiers by browser, then by profile.
    private typealias ProfileDesktops = [String: [String: String]]
    private static let profilesKey = "taskbar-profile-desktops"

    private let settings: SettingsStore
    private var launchObserver: (any NSObjectProtocol)?
    /// The Dock may still hold the old desktop of these apps until it restarts.
    private var changed: Set<String> = []
    /// Desktops of the browsers that are opening a profile.
    private var opening: [String: String] = [:]

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func start() {
        launchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let bundleID = app?.bundleIdentifier, let process = app?.processIdentifier else { return }
            MainActor.assumeIsolated { self?.launched(bundleID, process: process) }
        }
    }

    func stop() {
        if let launchObserver { NSWorkspace.shared.notificationCenter.removeObserver(launchObserver) }
        launchObserver = nil
    }

    func menuItems(for id: TaskbarItemID) -> [NSMenuItem] {
        let pin = profileDesktop(of: id).map(DesktopPin.only) ?? Desktops.pin(of: id.bundleID)
        return Desktops.list().choices(for: pin, isProfile: id.profile != nil).map { choice in
            ActionMenuItem(choice.title, checked: choice.isChecked) { [weak self] in
                do { try self?.set(choice.pin, for: id) } catch { NSAlert(error: error).runModal() }
            }
        }
    }

    /// The desktop saved for a browser profile, unless it was removed.
    func profileDesktop(of id: TaskbarItemID) -> String? {
        guard let profile = id.profile, let saved = try? settings.load(ProfileDesktops.self, for: Self.profilesKey),
              let desktop = saved[id.bundleID]?[profile], Desktops.list().ids.contains(desktop) else { return nil }
        return desktop
    }

    func set(_ pin: DesktopPin, for id: TaskbarItemID) throws {
        guard let profile = id.profile else { return try setApp(pin, for: id.bundleID) }
        var saved = try settings.load(ProfileDesktops.self, for: Self.profilesKey) ?? [:]
        saved[id.bundleID, default: [:]][profile] = pin.saved
        try settings.save(saved, for: Self.profilesKey)
        // The whole browser's desktop would win over the profile's.
        if Desktops.pin(of: id.bundleID) != .none { try setApp(.none, for: id.bundleID) }
    }

    /// Opens a profile on its desktop. macOS cannot move the window later, so the desktop is shown first.
    func open(_ id: TaskbarItemID, on desktop: String, focusWindow: () async -> Void) async throws {
        opening[id.bundleID] = desktop
        let wasRunning = !processes(of: id.bundleID).isEmpty
        defer {
            opening[id.bundleID] = nil
            // The browser was tied to the desktop only for its start. Its other profiles belong elsewhere.
            if !wasRunning { processes(of: id.bundleID).forEach { Desktops.apply(.none, to: $0) } }
        }
        try await Desktops.show(desktop) {
            try await AppLauncher.openWindow(id)
            await focusWindow()
        }
    }

    private func processes(of bundleID: String) -> [pid_t] {
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).map(\.processIdentifier)
    }

    private func setApp(_ pin: DesktopPin, for bundleID: String) throws {
        try Desktops.save(pin, for: bundleID)
        changed.insert(bundleID)
        processes(of: bundleID).forEach { Desktops.apply(pin, to: $0) }
    }

    private func launched(_ bundleID: String, process: pid_t) {
        let pin = opening[bundleID].map(DesktopPin.only) ?? Desktops.pin(of: bundleID)
        guard pin != .none || changed.contains(bundleID) else { return }
        Desktops.apply(pin, to: process)
    }
}
