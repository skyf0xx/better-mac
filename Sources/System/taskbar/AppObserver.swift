import ApplicationServices

/// Reports Accessibility notifications from one app until it is released.
@MainActor
final class AppObserver {
    private static let names = [
        kAXWindowCreatedNotification, kAXUIElementDestroyedNotification, kAXFocusedWindowChangedNotification,
        kAXMainWindowChangedNotification, kAXWindowMiniaturizedNotification, kAXWindowDeminiaturizedNotification,
        kAXTitleChangedNotification, kAXWindowResizedNotification, kAXApplicationHiddenNotification,
        kAXApplicationShownNotification,
    ]

    private let observer: AXObserver
    private let app: AXUIElement
    private let handler: () -> Void

    /// Nil when the app does not accept any notification, which is normal while it is still launching.
    init?(pid: pid_t, handler: @escaping () -> Void) {
        var created: AXObserver?
        guard AXObserverCreate(pid, appObserverCallback, &created) == .success, let created else { return nil }
        observer = created
        app = AXUIElementCreateApplication(pid)
        self.handler = handler
        let context = Unmanaged.passUnretained(self).toOpaque()
        let results = Self.names.map { AXObserverAddNotification(created, app, $0 as CFString, context) }
        guard results.contains(.success) else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
    }

    isolated deinit {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
    }

    fileprivate func received() { handler() }
}

private func appObserverCallback(
    observer: AXObserver, element: AXUIElement, name: CFString, context: UnsafeMutableRawPointer?
) {
    guard let context else { return }
    nonisolated(unsafe) let owner = context
    MainActor.assumeIsolated { Unmanaged<AppObserver>.fromOpaque(owner).takeUnretainedValue().received() }
}
