import AppKit
import DeskSystem

/// Glides an outline from a window's frame to its new one, then puts the window there.
///
/// The window changes once, at the end. Apps cannot redraw fast enough to follow every step.
@MainActor
final class WindowAnimator {
    private struct Move {
        let window: AppWindow
        let target: CGRect
        let area: CGRect
        let completion: (CGRect) -> Void
    }

    private static let duration: TimeInterval = 0.2

    private let outline = GlidingOutline()
    private var move: Move?
    private var timer: Timer?

    /// Calls `completion` with the frame the app accepted.
    func move(_ window: AppWindow, to target: CGRect, inside area: CGRect, completion: @escaping (CGRect) -> Void) {
        finish()
        guard let start = window.frame else { return }
        move = Move(window: window, target: target, area: area, completion: completion)
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return finish() }
        outline.glide(from: start, to: target, duration: Self.duration)
        let timer = Timer(timeInterval: Self.duration, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.finish() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Completes a move in progress at once.
    func finish() {
        timer?.invalidate()
        timer = nil
        guard let move else { return }
        self.move = nil
        let accepted = move.window.move(to: move.target, inside: move.area)
        outline.fadeOut()
        if let accepted { move.completion(accepted) }
    }
}
