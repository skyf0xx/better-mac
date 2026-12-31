import AppKit
import DeskRuntime

/// A bottom bar that replaces the macOS Dock while it runs.
@MainActor
public final class TaskbarFeature: Feature {
    public static let host = AppHost.shell
    public static let requiredPermissions = [Permission.accessibility]

    private let context: AppContext
    private var controller: TaskbarController?
    private var dock: DockTakeover?

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let dock = DockTakeover(settings: context.settings)
        let controller = try TaskbarController(settings: context.settings)
        self.dock = dock
        self.controller = controller
        controller.start()
        try dock.hide()
        if !Permission.screenRecording.isGranted { Permission.screenRecording.request() }
    }

    public func stop() {
        controller?.stop()
        controller = nil
        dock?.restore()
        dock = nil
    }

    public func menuItems() -> [NSMenuItem] {
        guard !Permission.screenRecording.isGranted else { return [] }
        return [ActionMenuItem("Allow Screen Recording for Window Previews…") {
            Permission.screenRecording.request()
            Permission.screenRecording.openSettings()
        }]
    }
}
