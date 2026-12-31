import AppKit
import DeskRuntime

/// Windows-style maximise, snap and close for every app.
@MainActor
public final class WindowsFeature: Feature {
    public static let host = AppHost.shell
    public static let requiredPermissions = [Permission.accessibility]

    private let context: AppContext
    private var exceptions: QuitExceptions?
    private var pointer: WindowPointerController?
    private var subscription: EventSubscription?

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let exceptions = try QuitExceptions(settings: context.settings)
        let pointer = WindowPointerController(quitter: LastWindowQuitter(exceptions: exceptions), settings: context.settings)
        subscription = try context.events.subscribe(
            to: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        ) { [pointer] type, event in pointer.handle(type, event) }
        self.exceptions = exceptions
        self.pointer = pointer
        QuitExceptions.active = exceptions
        WindowPointerController.active = pointer
    }

    public func stop() {
        if let subscription { context.events.unsubscribe(subscription) }
        subscription = nil
        pointer = nil
        exceptions = nil
        QuitExceptions.active = nil
    }

    public func menuItems() -> [NSMenuItem] {
        exceptions.map { [$0.menuItem()] } ?? []
    }
}
