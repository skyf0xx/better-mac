import DeskRuntime

/// File operations in Explorer. The panes start them; this ends them cleanly with the app.
@MainActor
public final class OperationsFeature: Feature {
    public static let host = AppHost.explorer

    public init(context: AppContext) {}

    public func start() throws {}

    public func stop() { FileOperations.shared.finishBeforeQuitting() }
}
