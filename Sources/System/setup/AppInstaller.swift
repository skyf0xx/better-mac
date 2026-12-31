import AppKit

public enum InstallError: LocalizedError {
    case stillRunning(String)

    public var errorDescription: String? {
        switch self {
        case .stillRunning(let name): "\(name) is still running. Quit it and try again."
        }
    }
}

/// Puts the app in Applications, in place of an older copy.
@MainActor
public enum AppInstaller {
    private static let quitWait = Duration.seconds(10)
    private static let poll = Duration.milliseconds(50)

    /// The old copy stays complete until the new one is, so a failed copy leaves a working app.
    nonisolated public static func copy(_ app: URL, into folder: URL) async throws -> URL {
        let files = FileManager.default
        let target = folder.appending(path: app.lastPathComponent, directoryHint: .isDirectory)
        let part = folder.appending(path: ".\(UUID().uuidString).app", directoryHint: .isDirectory)
        do {
            try files.copyItem(at: app, to: part)
            clearDownloadMark(part)
            if files.fileExists(atPath: target.path) {
                _ = try files.replaceItemAt(target, withItemAt: part)
            } else {
                try files.moveItem(at: part, to: target)
            }
        } catch {
            try? files.removeItem(at: part)
            throw error
        }
        return target
    }

    /// The user has already allowed this app to run. With the mark, macOS could block the same app again after installing.
    nonisolated private static func clearDownloadMark(_ app: URL) {
        let inside = FileManager.default.enumerator(at: app, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        for file in [app] + inside { removexattr(file.path, "com.apple.quarantine", XATTR_NOFOLLOW) }
    }

    /// Asks every other running copy to quit, so that each puts back what it changed, and waits until they have.
    public static func quitOthers(_ bundleIDs: [String]) async throws {
        let others = bundleIDs.flatMap(NSRunningApplication.runningApplications).filter { $0 != .current }
        others.forEach { $0.terminate() }
        let clock = ContinuousClock(), end = clock.now + quitWait
        while let app = others.first(where: { !$0.isTerminated }) {
            guard clock.now < end else { throw InstallError.stillRunning(app.localizedName ?? "An older copy") }
            try await Task.sleep(for: poll)
        }
    }

    /// Opens this copy even though another one with the same identifier, this process, is running.
    public static func open(_ app: URL) async throws {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
    }

    /// macOS does not look inside other apps for apps by itself.
    public static func register(_ app: URL) throws {
        let status = LSRegisterURL(app as CFURL, true)
        guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
