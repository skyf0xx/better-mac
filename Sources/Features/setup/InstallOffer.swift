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
            ? "This will update \(Product.name). Your settings will carry over to the new version."
            : "\(Product.name) will be copied to Applications and will start when you log in."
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
