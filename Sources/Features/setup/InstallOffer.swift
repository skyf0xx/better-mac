import AppKit
import DeskRuntime
import DeskSystem

/// Copies the app to Applications when it was opened from anywhere else.
@MainActor
public enum InstallOffer {
    /// - Returns: true when this copy must not run: it installs the app or quits.
    public static func takesOver(settings: SettingsStore) -> Bool {
        guard SetupState(settings: settings).plan.offersInstall else { return false }
        Task { await run() }
        return true
    }

    private static func run() async {
        let folder = URL(filePath: "/Applications", directoryHint: .isDirectory)
        let isUpdate = FileManager.default.fileExists(atPath: folder.appending(path: Product.app.lastPathComponent).path)
        let alert = NSAlert()
        alert.messageText = isUpdate ? "Update \(Product.name)?" : "Install \(Product.name)?"
        alert.informativeText = isUpdate
            ? "This replaces the copy in Applications. Your settings and pins stay."
            : "This copies the app to Applications and opens it there. It then starts when you log in, and Explorer opens when an app shows you a file."
        alert.addButton(withTitle: isUpdate ? "Update" : "Install")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            do {
                try await AppInstaller.quitOthers([Product.mainID, Product.explorerID])
                try await AppInstaller.open(AppInstaller.copy(Product.app, into: folder))
            } catch {
                NSApp.activate()
                NSAlert(error: error).runModal()
            }
        }
        NSApp.terminate(nil)
    }
}
