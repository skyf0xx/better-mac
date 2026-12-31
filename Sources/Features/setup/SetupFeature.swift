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
        let plan = SetupState(settings: settings).plan
        if plan.configures { configure() }
        if plan.showsWindow { window.show() }
    }

    public func stop() { window.close() }

    public func menuItems() -> [NSMenuItem] {
        let isOn = LoginItem.isOn
        return [
            ActionMenuItem("Set Up…") { [weak self] in self?.window.show() },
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
        alert.informativeText = "Your earlier file manager and the Dock come back, and the app goes to the Trash. Your settings are kept."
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
