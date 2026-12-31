import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Checks for a newer release when the app starts and once a day, and tells the user once about each one.
@MainActor
public final class UpdatesFeature: Feature {
    public static let host = AppHost.shell
    public static let menuGroup = MenuGroup.about

    private static let announcedKey = "announced-update"
    private static let pause = Duration.seconds(24 * 60 * 60)
    /// At login the network may not be up yet.
    private static let retry = Duration.seconds(60 * 60)

    private let context: AppContext
    private let installed: String
    private let latest: () async throws -> Release
    private var checking: Task<Void, Never>?
    private(set) var available: Release?

    public convenience init(context: AppContext) {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        self.init(context: context, installed: version ?? "0", latest: { try await ReleaseSource.latest() })
    }

    init(context: AppContext, installed: String, latest: @escaping () async throws -> Release) {
        self.context = context
        self.installed = installed
        self.latest = latest
    }

    public func start() throws {
        checking = Task { [weak self] in
            while !Task.isCancelled {
                var next = Self.pause
                do {
                    if let release = try await self?.check() { self?.announce(release) }
                } catch {
                    // Being offline is no reason to interrupt the user.
                    next = Self.retry
                }
                try? await Task.sleep(for: next)
            }
        }
    }

    public func stop() {
        checking?.cancel()
        checking = nil
    }

    public func menuItems() -> [NSMenuItem] {
        if let available {
            return [ActionMenuItem("Download Update \(available.version)…") { [weak self] in self?.download(available) }]
        }
        return [ActionMenuItem("Check for Updates…") { [weak self] in self?.checkNow() }]
    }

    /// The newer release, if there is one.
    @discardableResult
    func check() async throws -> Release? {
        let release = try await latest()
        available = release.isNewer(than: installed) ? release : nil
        return available
    }

    /// True the first time a version is seen.
    func isNews(_ release: Release) -> Bool {
        (try? context.settings.load(String.self, for: Self.announcedKey)) != release.version
    }

    private func announce(_ release: Release) {
        guard isNews(release) else { return }
        // If this cannot be saved, the user is only told again.
        try? context.settings.save(release.version, for: Self.announcedKey)
        offer(release)
    }

    private func checkNow() {
        Task {
            do {
                if let release = try await check() { return offer(release) }
                tell("Better Mac is up to date", "You have version \(installed), the newest one.")
            } catch {
                tell("Could not check for updates", "Check your internet connection and try again.")
            }
        }
    }

    private func offer(_ release: Release) {
        let alert = NSAlert()
        alert.messageText = "Better Mac \(release.version) is available"
        alert.informativeText = "You have version \(installed). Download the new one, open it and double-click Better Mac to update."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Later")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { download(release) }
    }

    private func download(_ release: Release) {
        NSWorkspace.shared.open(release.download)
    }

    private func tell(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate()
        alert.runModal()
    }
}
