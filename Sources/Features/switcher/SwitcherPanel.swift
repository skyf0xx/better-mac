import AppKit
import SwiftUI

/// Shows the switcher over everything on the main display without taking the keyboard.
@MainActor
final class SwitcherPanel {
    private let panel: NSPanel
    private let host: NSHostingView<SwitcherView>

    init(view: SwitcherView) {
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        host = NSHostingView(rootView: view)
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = host
    }

    static var screenSize: CGSize { NSScreen.screens.first?.frame.size ?? .zero }

    func show() {
        guard let screen = NSScreen.screens.first?.frame else { return }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let origin = NSPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2)
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }

    var isVisible: Bool { panel.isVisible }
}
