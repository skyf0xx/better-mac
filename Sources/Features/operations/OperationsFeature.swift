import DeskRuntime

/// File operations in Explorer. The panes start them; this ends them cleanly with the app.
@MainActor
public final class OperationsFeature: Feature {
    public static let host = AppHost.explorer

    private let copiedPath: CopiedPath

    public init(context: AppContext) {
        copiedPath = CopiedPath(settings: context.settings)
    }

    public func start() throws {
        // Losing the path only leaves the path box empty, and the clipboard still has it.
        FileOperations.shared.onCopyPath = { [copiedPath] in try? copiedPath.save($0) }
    }

    public func stop() { FileOperations.shared.finishBeforeQuitting() }
}
