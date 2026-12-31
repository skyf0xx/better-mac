import AppKit

extension CALayer {
    /// The look shared by the snap preview and the gliding outline.
    @MainActor
    func styleAsWindowOutline() {
        cornerRadius = 10
        borderWidth = 2
        borderColor = NSColor.controlAccentColor.cgColor
        backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.22).cgColor
    }
}

extension NSPanel {
    /// A clear panel above normal windows that lets every click through.
    static func outlineCanvas() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        return panel
    }
}
