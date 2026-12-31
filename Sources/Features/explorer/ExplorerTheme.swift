import AppKit
import SwiftUI

/// Colours modelled on Windows 11, for light and dark.
enum ExplorerTheme {
    static let strip = color(light: 0xE8E8E8, dark: 0x1C1C1C)
    static let bar = color(light: 0xF7F7F7, dark: 0x2B2B2B)
    static let content = color(light: 0xFFFFFF, dark: 0x191919)
    static let field = color(light: 0xFFFFFF, dark: 0x383838)
    static let line = color(light: 0xE0E0E0, dark: 0x3A3A3A)
    static let hover = color(light: 0xE5F3FF, dark: 0x353535)
    static let selection = color(light: 0xCCE8FF, dark: 0x4A5866)
    static let inactiveSelection = color(light: 0xE3E3E3, dark: 0x434343)
    static let accent = color(light: 0x0067C0, dark: 0x4CC2FF)

    private static func color(light: Int, dark: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1
            )
        }
    }
}

extension Color {
    init(_ color: NSColor) { self.init(nsColor: color) }
}

/// The text sizes people can choose from.
enum ExplorerTextSize: CGFloat, CaseIterable, Codable {
    case small = 13, medium = 14, large = 15, extraLarge = 17

    var title: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .extraLarge: "Extra large"
        }
    }
}

/// The chosen text size, and the measurements that grow with it. They are given as they are at Small.
@MainActor
@Observable
final class ExplorerText {
    static let shared = ExplorerText()
    var size = ExplorerTextSize.medium

    private var extra: CGFloat { size.rawValue - ExplorerTextSize.small.rawValue }

    static func points(_ small: CGFloat) -> CGFloat { small + shared.extra }
    static func icon(_ small: CGFloat) -> CGFloat { small + shared.extra * 2 }
    static func row(_ small: CGFloat) -> CGFloat { small + max(0, shared.extra - 1) * 2 }
    static var font: NSFont { .systemFont(ofSize: points(13)) }
}

/// A row with Explorer's soft hover and selection, instead of the solid Mac highlight.
final class SoftRowView: NSTableRowView {
    var radius: CGFloat = 0
    var inset: CGFloat = 0
    /// The short accent bar beside the chosen place.
    var showsAccentBar = false
    private var isHovered = false {
        didSet { needsDisplay = true }
    }

    override var isSelected: Bool {
        didSet { needsDisplay = true }
    }

    override var isEmphasized: Bool {
        didSet { needsDisplay = true }
    }

    /// Keeps the text dark on the light selection.
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func prepareForReuse() {
        super.prepareForReuse()
        isHovered = false
    }

    override func drawSelection(in dirtyRect: NSRect) {}

    override func drawBackground(in dirtyRect: NSRect) {
        super.drawBackground(in: dirtyRect)
        let fill: NSColor? = isSelected ? (isEmphasized || showsAccentBar ? ExplorerTheme.selection : ExplorerTheme.inactiveSelection)
            : (isHovered ? ExplorerTheme.hover : nil)
        guard let fill else { return }
        let area = bounds.insetBy(dx: inset, dy: inset > 0 ? 1 : 0)
        fill.setFill()
        NSBezierPath(roundedRect: area, xRadius: radius, yRadius: radius).fill()
        guard isSelected, showsAccentBar else { return }
        ExplorerTheme.accent.setFill()
        NSBezierPath(roundedRect: NSRect(x: area.minX, y: area.midY - 8, width: 3, height: 16), xRadius: 1.5, yRadius: 1.5).fill()
    }
}
