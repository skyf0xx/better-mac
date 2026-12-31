import AppKit

public struct OpeningApp: Equatable, Sendable {
    public let url: URL
    public let name: String
}

/// The apps that can open a file.
@MainActor
public enum OpenWith {
    /// The default app first, then the others by name.
    public static func apps(for file: URL) -> [OpeningApp] {
        let usual = NSWorkspace.shared.urlForApplication(toOpen: file)
        var seen = Set<String>()
        let all = NSWorkspace.shared.urlsForApplications(toOpen: file)
            .map { OpeningApp(url: $0, name: FileManager.default.displayName(atPath: $0.path).replacing(/\.app$/, with: "")) }
            .sorted { ($0.url == usual ? 0 : 1, $0.name.lowercased()) < ($1.url == usual ? 0 : 1, $1.name.lowercased()) }
        return all.filter { seen.insert($0.name).inserted }
    }

    public static func open(_ files: [URL], with app: URL) async throws {
        _ = try await NSWorkspace.shared.open(files, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
