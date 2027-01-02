import AppKit
import DeskCore

/// Shows one window at full size where it sits, over a dimmed screen, without switching to it.
@MainActor
final class PeekPanel {
    typealias Shot = (picture: CGImage, frame: CGRect)

    private static let openDelay = Duration.milliseconds(400)
    /// Long enough to move the pointer from one card to the next.
    private static let closeDelay = Duration.milliseconds(120)

    private let panel: NSPanel
    private let window = CALayer()
    private let shot: (WindowID) async -> Shot?
    private(set) var shown: WindowID?
    private var waiting: Task<Void, Never>?

    init(shot: @escaping (WindowID) async -> Shot?) {
        self.shot = shot
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = NSWindow.Level(rawValue: TaskbarPanel.stackLevel.rawValue - 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = NSColor.black.withAlphaComponent(0.45)
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.alphaValue = 0
        window.shadowOpacity = 0.5
        window.shadowRadius = 24
        window.shadowOffset = CGSize(width: 0, height: -8)
        let view = NSView()
        view.wantsLayer = true
        view.layer?.addSublayer(window)
        panel.contentView = view
    }

    /// Opens after a pause, or at once when another window is already showing.
    /// A minimised window has no full-size picture, so it shows nothing.
    func pointerEntered(_ target: TaskbarWindow) {
        guard !target.isMinimised else { return hide() }
        waiting?.cancel()
        let isOpen = shown != nil
        waiting = Task { [weak self] in
            if !isOpen { try? await Task.sleep(for: Self.openDelay) }
            guard !Task.isCancelled, let taken = await self?.shot(target.id), !Task.isCancelled else { return }
            self?.show(taken, of: target.id)
        }
    }

    func pointerLeft() {
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(for: Self.closeDelay)
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    func hide() {
        waiting?.cancel()
        guard shown != nil else { return }
        shown = nil
        PreviewMotion.run(PreviewMotion.dismissal) {
            panel.animator().alphaValue = 0
        } then: { [weak self, panel, window] in
            // Another window can have taken its place meanwhile.
            guard self?.shown == nil else { return }
            panel.orderOut(nil)
            window.contents = nil
        }
    }

    /// Turns a frame measured from the top left of the main display into AppKit's, measured from its bottom left.
    static func flipped(_ frame: CGRect, mainHeight: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: mainHeight - frame.maxY, width: frame.width, height: frame.height)
    }

    private func show(_ taken: Shot, of id: WindowID) {
        guard let main = NSScreen.screens.first else { return }
        let place = Self.flipped(taken.frame, mainHeight: main.frame.height)
        func covered(_ screen: NSScreen) -> CGFloat {
            let part = screen.frame.intersection(place)
            return part.isNull ? 0 : part.width * part.height
        }
        let screen = NSScreen.screens.max { covered($0) < covered($1) } ?? main
        panel.setFrame(screen.frame, display: false)
        if shown != nil {
            // From one window to the next.
            let fade = CATransition()
            fade.duration = PreviewMotion.duration(PreviewMotion.change)
            panel.contentView?.layer?.add(fade, forKey: kCATransition)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        window.contents = taken.picture
        window.frame = place.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
        CATransaction.commit()
        shown = id
        panel.orderFrontRegardless()
        PreviewMotion.run(PreviewMotion.change) { panel.animator().alphaValue = 1 }
    }
}
