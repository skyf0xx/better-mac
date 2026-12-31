import AppKit
import DeskRuntime
import DeskSystem

/// Configures the Mac on the first launch, asks for permissions, and uninstalls.
@MainActor
public final class SetupFeature: Feature {
    public static let host = AppHost.shell
    public static let menuGroup = MenuGroup.setup

    private let context: AppContext
    private var settings: SettingsStore { context.settings }
    private let model = SetupModel()
    private lazy var window = SetupWindow(model: model)
    private lazy var features = FeaturesWindow()

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let state = SetupState(settings: settings), plan = state.plan
        if plan.configures { configure() }
        context.onReopen = { [weak self] in self?.show() }
        window.onClose = { [weak self] in
            state.isUnfinished = false
            if state.takeFeaturesOffer() { self?.features.show() }
        }
        if plan.showsWindow || state.isUnfinished { show() }
    }

    /// Quitting leaves the setup unfinished: macOS reopens the app after some permissions, and the window then returns.
    public func stop() {
        context.onReopen = {}
        window.onClose = {}
        window.close()
        features.close()
    }

    private func show() {
        SetupState(settings: settings).isUnfinished = true
        window.show()
    }

    public func menuItems() -> [NSMenuItem] {
        let isOn = LoginItem.isOn
        return [
            ActionMenuItem("Start at Login", checked: isOn) { Self.reportingErrors { try LoginItem.setOn(!isOn) } },
            ActionMenuItem("Permissions…") { [weak self] in self?.show() },
        ]
    }

    public func menuItems(in group: MenuGroup) -> [NSMenuItem] {
        switch group {
        case .setup: menuItems()
        case .about: [ActionMenuItem("Features…") { [weak self] in self?.features.show() }]
        case .removal: [ActionMenuItem("Uninstall \(Product.name)…") { [weak self] in self?.uninstall() }]
        case .behaviour: []
        }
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
