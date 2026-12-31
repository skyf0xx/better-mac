import AppKit
import DeskRuntime
import DeskSystem

/// Cut and paste for files in Finder and on the desktop.
@MainActor
public final class ClipboardFeature: Feature {
    public static let host = AppHost.shell
    public static let requiredPermissions = [Permission.accessibility]

    private let context: AppContext
    private var cutter: FileCutter?
    private var subscription: EventSubscription?

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let events = context.events
        let cutter = FileCutter(clipboard: FileClipboard(), filesHaveKeyboard: { FinderFiles.hasKeyboard }) { keys in
            keys.forEach(events.post)
        }
        subscription = try events.subscribe(to: [.keyDown]) { [cutter] _, event in cutter.handle(event) }
        self.cutter = cutter
    }

    public func stop() {
        if let subscription { context.events.unsubscribe(subscription) }
        subscription = nil
        cutter?.forget()
        cutter = nil
    }
}
