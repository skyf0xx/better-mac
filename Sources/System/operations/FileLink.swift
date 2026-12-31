import Foundation

/// Finder aliases, which macOS also uses for its own apps in the Applications folder.
public enum FileLink {
    /// Returns nil for a file that is not an alias, or whose original is gone.
    public static func target(of file: URL) -> URL? {
        guard (try? file.resourceValues(forKeys: [.isAliasFileKey, .isSymbolicLinkKey])).map({ $0.isAliasFile == true && $0.isSymbolicLink != true }) == true
        else { return nil }
        return try? URL(resolvingAliasFileAt: file, options: [.withoutUI, .withoutMounting])
    }

    /// The folder an alias leads to, or nil when it leads to a file or an app.
    public static func folder(of file: URL) -> URL? {
        guard let target = target(of: file), let values = try? target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
              values.isDirectory == true, values.isPackage != true
        else { return nil }
        return target
    }
}
