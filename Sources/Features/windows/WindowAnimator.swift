import AppKit
import DeskCore
import DeskSystem

/// The path of one animated move.
struct FrameGlide {
    static let duration: TimeInterval = 0.2

    let start: CGRect
    let end: CGRect

    /// Starts fast and slows into place.
    func frame(at elapsed: TimeInterval) -> CGRect {
        let progress = min(max(elapsed / Self.duration, 0), 1)
        let eased = 1 - pow(1 - progress, 3)
        func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat { (from + (to - from) * eased).rounded() }
        return CGRect(
            x: mix(start.minX, end.minX), y: mix(start.minY, end.minY),
            width: mix(start.width, end.width), height: mix(start.height, end.height)
        )
    }
}

/// Glides one window at a time to a new frame.
@MainActor
final class WindowAnimator {
    private struct Move {
        let window: AppWindow
        let target: CGRect
        let area: CGRect
        let glide: FrameGlide
        let began: TimeInterval
        let completion: (CGRect) -> Void
    }

    private static let interval: TimeInterval = 1.0 / 120
    /// An app that takes longer than this to redraw would stutter, so its window goes straight to the end.
    private static let slowStep: TimeInterval = 0.05

    private var move: Move?
    private var timer: Timer?

    /// Calls `completion` with the frame the app accepted.
    func move(_ window: AppWindow, to target: CGRect, inside area: CGRect, completion: @escaping (CGRect) -> Void) {
        finish()
        guard let start = window.frame else { return }
        move = Move(
            window: window, target: target, area: area, glide: FrameGlide(start: start, end: target),
            began: ProcessInfo.processInfo.systemUptime, completion: completion
        )
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return finish() }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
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
        if let accepted = move.window.move(to: move.target, inside: move.area) { move.completion(accepted) }
    }

    private func step() {
        guard let move else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - move.began < FrameGlide.duration else { return finish() }
        let frame = move.glide.frame(at: now - move.began)
        move.window.element.set(position: frame.origin)
        move.window.setSize(frame.size)
        if ProcessInfo.processInfo.systemUptime - now > Self.slowStep { finish() }
    }
}
