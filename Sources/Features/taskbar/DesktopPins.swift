import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Keeps apps on the desktops the user chose, both now and each time they start.
@MainActor
final class DesktopPins {
    private var launchObserver: (any NSObjectProtocol)?
    /// The Dock may still hold the old desktop of these apps until it restarts.
    private var changed: Set<String> = []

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

    func menuItems(for bundleID: String) -> [NSMenuItem] {
        Desktops.list().choices(for: Desktops.pin(of: bundleID)).map { choice in
            ActionMenuItem(choice.title, checked: choice.isChecked) { [weak self] in self?.set(choice.pin, for: bundleID) }
        }
    }

    private func set(_ pin: DesktopPin, for bundleID: String) {
        do { try Desktops.save(pin, for: bundleID) } catch {
            NSAlert(error: error).runModal()
            return
        }
        changed.insert(bundleID)
        NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).forEach {
            Desktops.apply(pin, to: $0.processIdentifier)
        }
    }

    private func launched(_ bundleID: String, process: pid_t) {
        let pin = Desktops.pin(of: bundleID)
        guard pin != .none || changed.contains(bundleID) else { return }
        Desktops.apply(pin, to: process)
    }
}
