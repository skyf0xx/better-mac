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
///
/// A picture of the window makes the visible move, with the real window kept hidden underneath it. Without the Screen
/// Recording permission there is no picture, so the real window moves step by step.
@MainActor
final class WindowAnimator {
    private struct Move {
        let window: AppWindow
        let target: CGRect
        let area: CGRect
        let glide: FrameGlide
        let began: TimeInterval
        let completion: (CGRect) -> Void
        let picture: PictureGlide?
        /// The real window's size while hidden. It never exceeds the picture.
        let hiddenSize: CGSize
        var isHidden = false
    }

    private static let interval: TimeInterval = 1.0 / 120
    /// The picture must be on screen before the real window changes.
    private static let pictureDelay: TimeInterval = 0.025
    /// An app that takes longer than this to redraw would stutter, so its window goes straight to the end.
    private static let slowStep: TimeInterval = 0.05

    private var move: Move?
    private var timer: Timer?

    /// Calls `completion` with the frame the app accepted.
    func move(_ window: AppWindow, to target: CGRect, inside area: CGRect, completion: @escaping (CGRect) -> Void) {
        finish()
        guard let start = window.frame else { return }
        let isAnimated = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let picture = isAnimated
            ? WindowServer.picture(of: window.id).flatMap { PictureGlide(picture: $0, from: start, to: target) } : nil
        move = Move(
            window: window, target: target, area: area, glide: FrameGlide(start: start, end: target),
            began: ProcessInfo.processInfo.systemUptime, completion: completion,
            picture: picture,
            hiddenSize: CGSize(width: min(start.width, target.width), height: min(start.height, target.height))
        )
        guard isAnimated else { return finish() }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Completes a move in progress at once.
    func finish() {
        complete { $0.remove() }
    }

    private func complete(removingPicture remove: (PictureGlide) -> Void) {
        timer?.invalidate()
        timer = nil
        guard let move else { return }
        self.move = nil
        if let accepted = move.window.move(to: move.target, inside: move.area) { move.completion(accepted) }
        move.picture.map(remove)
    }

    private func step() {
        guard let move else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - move.began
        guard elapsed < FrameGlide.duration else { return complete { $0.fadeOutAfterRedraw() } }
        if let picture = move.picture {
            if elapsed > Self.pictureDelay, let frame = picture.frame { keepHidden(behind: frame) }
            return
        }
        let frame = move.glide.frame(at: elapsed)
        move.window.element.set(position: frame.origin)
        move.window.setSize(frame.size)
        if ProcessInfo.processInfo.systemUptime - now > Self.slowStep { finish() }
    }

    /// Resizes the real window once at most, then only moves it, which costs the app no redraw.
    private func keepHidden(behind picture: CGRect) {
        guard let move else { return }
        if !move.isHidden {
            self.move?.isHidden = true
            if move.hiddenSize != move.glide.start.size { move.window.setSize(move.hiddenSize) }
        }
        move.window.element.set(position: CGPoint(
            x: (picture.midX - move.hiddenSize.width / 2).rounded(), y: (picture.midY - move.hiddenSize.height / 2).rounded()
        ))
    }
}
