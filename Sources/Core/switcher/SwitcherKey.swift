import CoreGraphics

/// What a key press means to the switcher.
public enum SwitcherKey: Equatable, Sendable {
    case move(SwitcherSelection.Move)
    case cancel
    case other

    public init(_ key: CGKeyCode, flags: CGEventFlags) {
        switch key {
        case 48: self = .move(flags.contains(.maskShift) ? .previous : .next)
        case 124: self = .move(.next)
        case 123: self = .move(.previous)
        case 126: self = .move(.up)
        case 125: self = .move(.down)
        case 53: self = .cancel
        default: self = .other
        }
    }

    /// Command-Tab, with or without Shift.
    public static func opens(_ key: CGKeyCode, flags: CGEventFlags) -> Bool {
        key == 48 && flags.intersection([.maskCommand, .maskAlternate, .maskControl]) == .maskCommand
    }
}
