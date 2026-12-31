import CoreGraphics

/// The shortcuts that act on files in Finder.
public enum FileShortcut: Equatable, Sendable {
    case cut
    case copy
    case paste

    /// Nil when Command is not the only modifier. Caps Lock is ignored.
    public init?(key: CGKeyCode, flags: CGEventFlags) {
        guard flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl]) == .maskCommand else { return nil }
        switch key {
        case 7: self = .cut
        case 8: self = .copy
        case 9: self = .paste
        default: return nil
        }
    }
}
