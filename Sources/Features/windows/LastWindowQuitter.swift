import AppKit
import DeskCore
import DeskSystem

/// Asks an app to quit once its red button has closed its last window.
@MainActor
final class LastWindowQuitter {
    private static let interval = Duration.milliseconds(250)
    /// Lets an app that swaps one window for another show the new one.
    private static let settling = Duration.milliseconds(500)

    private let exceptions: QuitExceptions
    private var watched: Set<WindowID> = []

    init(exceptions: QuitExceptions) {
        self.exceptions = exceptions
    }

    func closeClicked(_ window: AppWindow) {
        guard let app = window.app, app.activationPolicy == .regular, let bundleID = app.bundleIdentifier,
              !exceptions.rule.keepsRunning(bundleID), watched.insert(window.id).inserted else { return }
        let openAtClick = WindowServer.windows(of: window.pid).count
        Task {
            defer { watched.remove(window.id) }
            guard await closes(window, openAtClick: openAtClick) else { return }
            try? await Task.sleep(for: Self.settling)
            let remaining = WindowServer.windows(of: window.pid).count
            if !app.isTerminated, exceptions.rule.shouldQuit(bundleID, remainingWindows: remaining) {
                app.terminate()
            }
        }
    }

    private func closes(_ window: AppWindow, openAtClick: Int) async -> Bool {
        var watch = CloseWatch(clickedAt: ProcessInfo.processInfo.systemUptime)
        while true {
            try? await Task.sleep(for: Self.interval)
            let open = WindowServer.windows(of: window.pid)
            let exists = open.contains(window.id)
            // Some apps ask about unsaved work in a separate window instead of a sheet.
            let isPrompting = exists && (window.hasSheet || open.count > openAtClick)
            switch watch.update(windowExists: exists, isPrompting: isPrompting, at: ProcessInfo.processInfo.systemUptime) {
            case .waiting: continue
            case .closed: return true
            case .cancelled: return false
            }
        }
    }
}
