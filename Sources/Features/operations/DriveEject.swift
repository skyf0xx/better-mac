import AppKit
import DeskSystem

/// Ejects a drive the user chose, and says so when an app still uses it.
@MainActor
enum DriveEject {
    static func run(_ drive: URL, window: NSWindow?) {
        let name = LocationNames.name(of: .at(drive))
        Task {
            do { try await DriveEjector.eject(drive) } catch {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "“\(name)” can’t be ejected"
                alert.informativeText = "An app may still be using it. Close its files and try again."
                if let window { _ = await alert.beginSheetModal(for: window) } else { alert.runModal() }
            }
        }
    }
}
