import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Turns clicks and drags on window controls and title bars into window actions.
@MainActor
final class WindowPointerController {
    private enum Press {
        case none
        /// The click is ours; `button` is where it must be released to count.
        case green(AppWindow, button: CGRect)
        /// The second click of a double-click that has already acted.
        case swallowed
        case close(AppWindow)
        case drag(WindowDrag, AppWindow, restore: CGRect)
    }

    /// Reading a window's frame asks its app, so drags sample it instead of following every event.
    private static let sampling: TimeInterval = 0.03
    /// macOS keeps moving the window until just after the button is released.
    private static let dragEnd = Duration.milliseconds(60)

    /// Other utilities may trim a window shortly after it is placed.
    private static let settleInterval = Duration.milliseconds(150)
    private static let settleChecks = 10

    /// The controller of the running windows feature, for the taskbar to report a new height to.
    static weak var active: WindowPointerController?

    private static let placementsKey = "window-placements"

    private let quitter: LastWindowQuitter
    private let settings: SettingsStore
    private let overlay = SnapOverlay()
    private let animator = WindowAnimator()
    /// Saved, so that a window still restores to its own size after a restart.
    private(set) var placements: WindowPlacements {
        didSet {
            // Losing these only means a window restores to a standard size.
            if placements != oldValue { try? settings.save(placements, for: Self.placementsKey) }
        }
    }
    private var press = Press.none
    private var pressCount = 0
    private var lastSample: TimeInterval = 0

    init(quitter: LastWindowQuitter, settings: SettingsStore) {
        self.quitter = quitter
        self.settings = settings
        placements = (try? settings.load(WindowPlacements.self, for: Self.placementsKey)) ?? WindowPlacements()
    }

    /// Moves maximised and snapped windows from one usable area to another. They keep the size they restore to.
    func refit(_ windows: [AppWindow], from old: CGRect, to new: CGRect) {
        // A window still on its way to its place is not recognised.
        animator.finish()
        for window in windows {
            guard let frame = window.frame, let zone = SnapZone.filled(by: frame, in: old), window.isResizable, !window.isFullScreen
            else { continue }
            let restore = placements.savedFrame(window.id, frame: frame)
            guard let accepted = window.move(to: zone.frame(in: new), inside: new), let restore else { continue }
            record(window, at: accepted, restore: restore, maximised: zone == .top)
        }
    }

    func handle(_ type: CGEventType, _ event: CGEvent) -> EventDecision {
        switch type {
        case .leftMouseDown: pressed(event)
        case .leftMouseDragged: dragged(to: event.location)
        case .leftMouseUp: released(at: event.location)
        default: .pass
        }
    }

    private func pressed(_ event: CGEvent) -> EventDecision {
        // A frame read halfway through a move would be saved as the window's own size.
        animator.finish()
        press = .none
        pressCount += 1
        let modifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        guard event.flags.isDisjoint(with: modifiers) else { return .pass }
        let isDoubleClick = event.getIntegerValueField(.mouseEventClickState) == 2

        switch PointerTarget.at(event.location) {
        case .greenButton(let window) where window.isResizable:
            guard let button = AccessibilityElement.at(event.location)?.frame else { return .pass }
            press = .green(window, button: button)
            return .consume
        case .titleBar(let window) where isDoubleClick && window.isResizable:
            toggle(window)
            press = .swallowed
            return .consume
        case .titleBar(let window) where window.isResizable:
            guard let frame = window.frame else { return .pass }
            let restore = placements.savedFrame(window.id, frame: frame) ?? frame
            press = .drag(WindowDrag(window: window.id, startFrame: frame), window, restore: restore)
            return .pass
        case .closeButton(let window):
            press = .close(window)
            return .pass
        case .emptyMenuBar where isDoubleClick:
            if let window = AppWindow.focused(), window.isResizable, !window.isFullScreen { toggle(window) }
            return .pass
        default:
            return .pass
        }
    }

    private func dragged(to point: CGPoint) -> EventDecision {
        switch press {
        case .green, .swallowed: return .consume
        case .none, .close: return .pass
        case .drag(var drag, let window, let restore):
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastSample >= Self.sampling else { return .pass }
            lastSample = now
            guard let frame = window.frame else { return .pass }
            let layout = Displays.layout()
            let wasMoving = drag.isMoving
            drag.update(pointer: point, frame: frame, layout: layout)
            if drag.isMoving, !wasMoving, restore != drag.startFrame { detach(window, from: frame, to: restore, pointer: point) }
            press = .drag(drag, window, restore: restore)
            if let zone = drag.zone, let display = layout.display(at: point) {
                overlay.show(zone.frame(in: layout.usableArea(of: display)))
            } else {
                overlay.hide()
            }
            return .pass
        }
    }

    private func released(at point: CGPoint) -> EventDecision {
        let finished = press
        press = .none
        overlay.hide()
        switch finished {
        case .none: return .pass
        case .swallowed: return .consume
        case .green(let window, let button):
            if button.insetBy(dx: -2, dy: -2).contains(point) {
                window.app?.activate()
                AXUIElementPerformAction(window.element.raw, kAXRaiseAction as CFString)
                toggle(window)
            }
            return .consume
        case .close(let window):
            quitter.closeClicked(window)
            return .pass
        case .drag(let drag, let window, let restore):
            let layout = Displays.layout()
            guard drag.isMoving, let zone = SnapZone.at(point, in: layout), let display = layout.display(at: point) else { return .pass }
            Task {
                try? await Task.sleep(for: Self.dragEnd)
                place(window, in: zone.frame(in: layout.usableArea(of: display)), restore: restore, layout: layout, maximised: zone == .top)
            }
            return .pass
        }
    }

    private func toggle(_ window: AppWindow) {
        let layout = Displays.layout()
        guard let frame = window.frame, let display = layout.display(for: frame) else { return }
        let area = layout.usableArea(of: display)
        let target = placements.toggleTarget(window.id, frame: frame, area: area)
        if placements.isMaximised(window.id, frame: frame, area: area) {
            placements.forget(window.id)
            animator.move(window, to: target, inside: area) { _ in }
        } else {
            let restore = placements.savedFrame(window.id, frame: frame) ?? frame
            place(window, in: target, restore: restore, layout: layout, maximised: true)
        }
    }

    private func place(_ window: AppWindow, in target: CGRect, restore: CGRect, layout: ScreenLayout, maximised: Bool) {
        guard let display = layout.display(for: target) else { return }
        animator.move(window, to: target, inside: layout.usableArea(of: display)) { [weak self] accepted in
            self?.record(window, at: accepted, restore: restore, maximised: maximised)
            self?.followTrims(window, from: accepted, restore: restore, maximised: maximised)
        }
    }

    private func followTrims(_ window: AppWindow, from accepted: CGRect, restore: CGRect, maximised: Bool) {
        let pressesSoFar = pressCount
        Task {
            var recorded = accepted
            for _ in 0..<Self.settleChecks {
                try? await Task.sleep(for: Self.settleInterval)
                guard pressCount == pressesSoFar, let current = window.frame else { return }
                if current != recorded {
                    record(window, at: current, restore: restore, maximised: maximised)
                    recorded = current
                }
            }
        }
    }

    private func record(_ window: AppWindow, at frame: CGRect, restore: CGRect, maximised: Bool) {
        placements.forget(window.id)
        placements.place(window.id, from: restore, accepted: frame, maximised: maximised)
    }

    private func detach(_ window: AppWindow, from placed: CGRect, to saved: CGRect, pointer: CGPoint) {
        placements.forget(window.id)
        let target = WindowPlacements.detachedFrame(saved: saved, placed: placed, pointer: pointer)
        window.setSize(target.size)
        window.element.set(position: target.origin)
    }
}
