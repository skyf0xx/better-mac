import AppKit
import DeskCore

/// Failed searches for windows on other Spaces. A busy app can fail one, so each is tried again, but only a few times:
/// some windows are never found, and every search holds up the main thread.
struct WindowSearches {
    static let wait = Duration.seconds(10)
    static let limit = 5

    private var failures: [WindowID: (count: Int, last: ContinuousClock.Instant)] = [:]

    func due(_ wanted: Set<WindowID>, at now: ContinuousClock.Instant) -> Set<WindowID> {
        wanted.filter { id in
            guard let failure = failures[id] else { return true }
            return failure.count < Self.limit && failure.last.duration(to: now) >= Self.wait
        }
    }

    /// Forgets the windows that no longer need a search.
    mutating func record(_ searched: Set<WindowID>, missing: Set<WindowID>, at now: ContinuousClock.Instant) {
        failures = failures.filter { missing.contains($0.key) }
        for id in searched.intersection(missing) { failures[id] = ((failures[id]?.count ?? 0) + 1, now) }
    }
}

/// Windows that an app keeps in memory but no longer lists: closed ones and background tabs. The window server still has them.
struct UnlistedWindows {
    private(set) var ids: Set<WindowID> = []

    /// An app that has just woken, or whose Space has just changed, can leave out windows that are open. Its list counts
    /// only when it has a window of the current Space.
    static func isReliable(listed: Set<WindowID>, current: Set<WindowID>) -> Bool { !listed.isDisjoint(with: current) }

    mutating func update(listed: Set<WindowID>, current: Set<WindowID>, elsewhere: Set<WindowID>) {
        if Self.isReliable(listed: listed, current: current) { ids.formUnion(current) }
        ids.subtract(listed)
        ids.formIntersection(current.union(elsewhere))
    }
}

public struct CatalogSubscription: Sendable {
    let id: Int
}

/// Keeps an up-to-date list of every normal app's windows on every Space.
@MainActor
public final class WindowCatalog {
    private struct Entry {
        let window: AppWindow
        var title: String
        var isMinimised: Bool
    }

    private struct TrackedApp {
        let bundleID: String
        var observer: AppObserver?
        var entries: [Entry] = []
        var unlisted = UnlistedWindows()
        var searches = WindowSearches()
    }

    /// Groups bursts of notifications into one refresh.
    private static let debounce = Duration.milliseconds(80)
    /// Launching apps cannot be watched until they are ready.
    private static let watchRetries = [Duration.milliseconds(200), .milliseconds(400), .seconds(1), .seconds(2), .seconds(5)]
    /// Apps answer slowly, or wrongly, for a while after the Mac wakes.
    private static let wakeChecks = [Duration.zero, .seconds(2), .seconds(10), .seconds(30)]
    private static let unlocked = Notification.Name("com.apple.screenIsUnlocked")
    /// Smaller windows on other Spaces are helpers that apps never show.
    private static let smallestWindow = CGSize(width: 120, height: 80)

    private var apps: [pid_t: TrackedApp] = [:]
    private var pending: Set<pid_t> = []
    private var refreshTask: Task<Void, Never>?
    private var wakeTask: Task<Void, Never>?
    private var tokens: [any NSObjectProtocol] = []
    private var unlockToken: (any NSObjectProtocol)?

    /// The one catalog every feature shares, so each app is watched once.
    public static let shared = WindowCatalog()

    private var subscribers: [Int: () -> Void] = [:]
    private var nextSubscriber = 0

    init() {}

    /// Calls `handler` now and after any change to the windows or the active window. The first subscriber starts the catalog.
    public func subscribe(_ handler: @escaping () -> Void) -> CatalogSubscription {
        nextSubscriber += 1
        subscribers[nextSubscriber] = handler
        if subscribers.count == 1 { start() } else { handler() }
        return CatalogSubscription(id: nextSubscriber)
    }

    /// The last subscriber to leave stops the catalog.
    public func unsubscribe(_ subscription: CatalogSubscription) {
        guard subscribers.removeValue(forKey: subscription.id) != nil else { return }
        if subscribers.isEmpty { stop() }
    }

    public private(set) var activeWindow: WindowID?

    public var windows: [TaskbarWindow] {
        apps.sorted { $0.key < $1.key }.flatMap { _, app in
            app.entries.map { entry in
                let title = BrowserTitle(entry.title, bundleID: app.bundleID)
                return TaskbarWindow(
                    id: entry.window.id, item: TaskbarItemID(bundleID: app.bundleID, profile: title.profile),
                    title: title.page, isMinimised: entry.isMinimised
                )
            }
        }
    }

    public func window(_ id: WindowID) -> AppWindow? {
        for app in apps.values {
            if let entry = app.entries.first(where: { $0.window.id == id }) { return entry.window }
        }
        return nil
    }

    /// Looks again at the app that owns a window. macOS does not report a window closing on another Space.
    public func recheck(_ id: WindowID) {
        if let window = window(id) { schedule(window.pid) }
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (pid_t?) -> Void) {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { note in
                let pid = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.pid
                MainActor.assumeIsolated { handler(pid) }
            })
        }
        observe(NSWorkspace.didLaunchApplicationNotification) { [weak self] in $0.map { self?.track($0) } }
        observe(NSWorkspace.didTerminateApplicationNotification) { [weak self] pid in
            guard let self else { return }
            if let pid {
                apps[pid] = nil
            } else {
                // An app without a process identifier cannot be looked up once it has quit.
                apps = apps.filter { ProcessList.isRunning($0.key) }
            }
            updateActiveWindow()
            announce()
        }
        observe(NSWorkspace.didActivateApplicationNotification) { [weak self] in $0.map { self?.track($0) } }
        observe(NSWorkspace.activeSpaceDidChangeNotification) { [weak self] _ in self?.scheduleAll() }
        observe(NSWorkspace.didWakeNotification) { [weak self] _ in self?.recheckAfterWaking() }
        unlockToken = DistributedNotificationCenter.default().addObserver(forName: Self.unlocked, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recheckAfterWaking() }
        }
        for app in NSWorkspace.shared.runningApplications { app.pid.map(track) }
        refreshTask?.cancel()
        refreshPending()
    }

    func stop() {
        refreshTask?.cancel()
        refreshTask = nil
        wakeTask?.cancel()
        wakeTask = nil
        unlockToken.map(DistributedNotificationCenter.default().removeObserver)
        unlockToken = nil
        tokens.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        tokens.removeAll()
        apps.removeAll()
        pending.removeAll()
    }

    private func announce() {
        subscribers.sorted { $0.key < $1.key }.forEach { $0.value() }
    }

    private func track(_ pid: pid_t) {
        if apps[pid] == nil {
            // An app can become a normal one after launch, so activation tries again.
            guard let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular,
                  let bundleID = app.bundleIdentifier else { return }
            apps[pid] = TrackedApp(bundleID: bundleID)
            if !watch(pid) { retryWatching(pid) }
        }
        schedule(pid)
    }

    /// Returns false when the app is not ready to be watched.
    private func watch(_ pid: pid_t) -> Bool {
        guard apps[pid] != nil, apps[pid]?.observer == nil else { return true }
        apps[pid]?.observer = AppObserver(pid: pid) { [weak self] in self?.schedule(pid) }
        return apps[pid]?.observer != nil
    }

    private func retryWatching(_ pid: pid_t) {
        Task { [weak self] in
            for delay in Self.watchRetries {
                try? await Task.sleep(for: delay)
                guard let self else { return }
                guard watch(pid) else { continue }
                // Changes made before the app could be watched went unreported.
                if apps[pid] != nil { schedule(pid) }
                return
            }
        }
    }

    private func scheduleAll() {
        apps.keys.forEach(schedule)
    }

    /// Searches that failed before or during the sleep start over.
    private func recheckAfterWaking() {
        wakeTask?.cancel()
        wakeTask = Task { [weak self] in
            for pid in self?.apps.keys.map({ $0 }) ?? [] { self?.apps[pid]?.searches = WindowSearches() }
            for delay in Self.wakeChecks {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self else { return }
                scheduleAll()
            }
        }
    }

    private func schedule(_ pid: pid_t) {
        pending.insert(pid)
        guard refreshTask == nil else { return }
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: Self.debounce)
            guard !Task.isCancelled else { return }
            self?.refreshPending()
        }
    }

    private func refreshPending() {
        refreshTask = nil
        let due = pending
        pending.removeAll()
        due.forEach(refresh)
        updateActiveWindow()
        announce()
    }

    private func refresh(_ pid: pid_t) {
        // A busy app may not answer. Its last known windows stay.
        guard var app = apps[pid],
              let listed: [AXUIElement] = AccessibilityElement.app(pid).value(kAXWindowsAttribute) else { return }
        let here = listed.compactMap { AppWindow(AccessibilityElement($0)) }.filter(Self.isUserWindow)
        let server = Self.serverWindows(of: pid)
        let hereIDs = Set(here.map(\.id))
        let listedIDs = Set(listed.compactMap { WindowServer.id(of: AccessibilityElement($0)) })
        app.unlisted.update(listed: listedIDs, current: server.current, elsewhere: server.elsewhere)

        let known = app.entries.map(\.window).filter { !hereIDs.contains($0.id) && !$0.element.isGone }
        let isReliable = UnlistedWindows.isReliable(listed: listedIDs, current: server.current)
        // Listed windows are missing from `here` when the app was too slow to describe them.
        let unconfirmed = known.filter { server.current.contains($0.id) && (!isReliable || listedIDs.contains($0.id)) }
        let distantIDs = server.elsewhere.subtracting(hereIDs).subtracting(app.unlisted.ids)
        var distant = known.filter { distantIDs.contains($0.id) }
        let now = ContinuousClock.now
        let missing = app.searches.due(distantIDs.subtracting(distant.map(\.id)), at: now)
        let found = DistantWindows.find(missing, of: pid).filter(Self.isUserWindow)
        distant += found
        app.searches.record(missing, missing: distantIDs.subtracting(distant.map(\.id)), at: now)

        let old = Dictionary(app.entries.map { ($0.window.id, $0) }, uniquingKeysWith: { first, _ in first })
        app.entries = (here + unconfirmed + distant).map { window in
            Entry(
                window: window, title: window.element.value(kAXTitleAttribute) ?? old[window.id]?.title ?? "",
                isMinimised: window.element.value(kAXMinimizedAttribute) ?? old[window.id]?.isMinimised ?? false
            )
        }
        apps[pid] = app
    }

    private func updateActiveWindow() {
        let focused = AppWindow.focused()?.id
        activeWindow = focused.flatMap { window($0) == nil ? nil : $0 }
    }

    private static func isUserWindow(_ window: AppWindow) -> Bool {
        window.element.subrole == kAXStandardWindowSubrole || window.element.element(kAXMinimizeButtonAttribute) != nil
    }

    private static func serverWindows(of pid: pid_t) -> (current: Set<WindowID>, elsewhere: Set<WindowID>) {
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var current: Set<WindowID> = [], elsewhere: Set<WindowID> = []
        let showing = WindowServer.showingSpaces()
        for info in list {
            guard info[kCGWindowOwnerPID as String] as? pid_t == pid, info[kCGWindowLayer as String] as? Int == 0,
                  info[kCGWindowAlpha as String] as? Double ?? 0 > 0,
                  let number = info[kCGWindowNumber as String] as? CGWindowID,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds),
                  frame.width >= smallestWindow.width, frame.height >= smallestWindow.height else { continue }
            if WindowServer.isShowing(number, on: showing) {
                current.insert(WindowID(number))
            } else if WindowServer.isAssigned(number, to: WindowServer.everySpace) {
                elsewhere.insert(WindowID(number))
            }
        }
        return (current, elsewhere)
    }
}

private extension AccessibilityElement {
    /// True once the window is closed. An app that is too slow to answer gives another error.
    var isGone: Bool {
        var role: CFTypeRef?
        return AXUIElementCopyAttributeValue(raw, kAXRoleAttribute as CFString, &role) == .invalidUIElement
    }
}
