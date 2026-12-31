import DeskRuntime
import DeskSystem

/// Search, previews and archives in Explorer. The panes start them; this clears what the last session left.
@MainActor
public final class ToolsFeature: Feature {
    public static let host = AppHost.explorer

    public init(context: AppContext) {}

    public func start() throws { ArchiveReader.removeOpenedFiles() }
    public func stop() {}
}
