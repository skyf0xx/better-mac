import AppKit
import SwiftUI

/// The bar itself. It shows on every Space and never takes focus from the active app.
final class TaskbarPanel: NSPanel {
    /// How far maximised and snapped windows reach under the bar. It hides their bottom edge, so the resize pointer does
    /// not appear along the boundary.
    static let windowOverlap: CGFloat = 6

    /// Above the Dock, which Mission Control brings out even while it is hidden.
    static let stackLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1)

    private let model: TaskbarModel

    init(model: TaskbarModel) {
        self.model = model
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = Self.stackLevel
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        let background = NSVisualEffectView()
        background.material = .sidebar
        background.blendingMode = .behindWindow
        background.state = .active
        let host = NSHostingView(rootView: TaskbarView(model: model))
        host.autoresizingMask = [.width, .height]
        background.addSubview(host)
        contentView = background
        fitToScreen()
        host.frame = background.bounds
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func fitToScreen() {
        guard let screen = NSScreen.screens.first else { return }
        model.width = screen.frame.width
        setFrame(NSRect(x: screen.frame.minX, y: screen.frame.minY, width: screen.frame.width, height: model.size.barHeight), display: true)
    }
}
