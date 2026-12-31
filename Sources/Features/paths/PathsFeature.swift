import AppKit
import DeskRuntime
import DeskSystem

/// A three-finger tap in an open or save dialog opens the path box with the last path copied in Explorer. In Explorer it
/// selects the address bar.
@MainActor
public final class PathsFeature: Feature {
    public static let host = AppHost.shell
    public static let requiredPermissions = [Permission.accessibility]

    private let context: AppContext
    private var taps: TrackpadTaps?
    private var filling: Task<Void, Never>?

    public init(context: AppContext) {
        self.context = context
    }

    public func start() throws {
        let taps = TrackpadTaps { [weak self] in self?.tapped() }
        try taps.start()
        self.taps = taps
    }

    public func stop() {
        taps?.stop()
        taps = nil
        filling?.cancel()
        filling = nil
    }

    private func tapped() {
        guard filling == nil else { return }
        // Explorer's own dialogs keep the path box.
        guard let dialog = FileDialog.inFront() else {
            if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Product.explorerID { AddressRequest().send() }
            return
        }
        let path = CopiedPath(settings: context.settings).value
        filling = Task { [weak self, events = context.events] in
            _ = await dialog.openPathBox(filledWith: path, post: events.post)
            self?.filling = nil
        }
    }
}
