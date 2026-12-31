import AppKit
import DeskRuntime
import DeskSystem

/// Configures the Mac on the first launch, asks for permissions, and uninstalls.
@MainActor
public final class SetupFeature: Feature {
    public static let host = AppHost.shell

    private let settings: SettingsStore
    private let model = SetupModel()
    private lazy var window = SetupWindow(model: model)

    public init(context: AppContext) {
        settings = context.settings
    }

    public func start() throws {
        let state = SetupState(settings: settings), plan = state.plan
        if plan.configures { configure() }
        window.onClose = { state.isUnfinished = false }
        if plan.showsWindow || state.isUnfinished { show() }
    }

    /// Quitting leaves the setup unfinished: macOS reopens the app after some permissions, and the window then returns.
    public func stop() {
        window.onClose = {}
        window.close()
    }

    private func show() {
        SetupState(settings: settings).isUnfinished = true
        window.show()
    }

    public func menuItems() -> [NSMenuItem] {
        let isOn = LoginItem.isOn
        return [
            ActionMenuItem("Set Up…") { [weak self] in self?.show() },
            ActionMenuItem("Start at Login", checked: isOn) { Self.reportingErrors { try LoginItem.setOn(!isOn) } },
            ActionMenuItem("Uninstall…") { [weak self] in self?.uninstall() },
        ]
    }

    private func configure() {
        model.problems = SetupActions(settings: settings).configure()
        model.wasConfigured = true
        Self.reportingErrors { try SetupState(settings: settings).markConfigured() }
    }

    private func uninstall() {
        let alert = NSAlert()
        alert.messageText = "Uninstall \(Product.name)?"
        alert.informativeText = "The Mac Dock and your previous file manager will be restored. Your settings will still remain in case you reinstall."
        alert.addButton(withTitle: "Uninstall")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            do {
                try await SetupActions(settings: settings).uninstall()
                NSApp.terminate(nil)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    private static func reportingErrors(_ step: () throws -> Void) {
        do { try step() } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}
