import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// The changes that installing makes to the Mac, and their undoing.
@MainActor
struct SetupActions {
    let settings: SettingsStore

    private var defaultManager: DefaultManagerSwitch {
        DefaultManagerSwitch(settings: settings, bundleID: Product.explorerID)
    }

    /// Every step is tried. Returns what did not work.
    func configure() -> [String] {
        var problems: [String] = []
        func attempt(_ problem: String, _ step: () throws -> Void) {
            do { try step() } catch { problems.append("\(problem): \(error.localizedDescription)") }
        }
        attempt("Explorer could not be added to macOS") { try AppInstaller.register(Product.explorer) }
        attempt("Start at login could not be turned on") { try LoginItem.setOn(true) }
        attempt("Explorer could not take over “Show in Finder”") { try defaultManager.setOn(true) }
        attempt("Apps and Explorer could not be pinned to the taskbar") {
            try TaskbarPins(settings: settings).pinFirst([Product.appsID, Product.explorerID].map { TaskbarItemID(bundleID: $0) })
        }
        return problems
    }

    /// The Dock comes back when the app quits.
    func uninstall() async throws {
        try await AppInstaller.quitOthers([Product.explorerID])
        try defaultManager.setOn(false)
        try LoginItem.setOn(false)
        try SetupState(settings: settings).forget()
        try FileManager.default.trashItem(at: Product.app, resultingItemURL: nil)
    }

    static func openExplorer() {
        NSWorkspace.shared.openApplication(at: Product.explorer, configuration: NSWorkspace.OpenConfiguration())
    }
}
