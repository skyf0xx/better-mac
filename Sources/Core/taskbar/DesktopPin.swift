/// Which desktops an app belongs to.
public enum DesktopPin: Equatable, Sendable {
    case none
    case all
    /// The identifier of one desktop. macOS leaves the first desktop's identifier empty.
    case only(String)

    private static let everyDesktop = "AllSpaces"

    /// An app tied to a desktop that was removed belongs to none.
    public init(saved: String?, desktops: DesktopList) {
        switch saved {
        case Self.everyDesktop: self = .all
        case let id? where desktops.ids.contains(id): self = .only(id)
        default: self = .none
        }
    }

    /// The form macOS saves.
    public var saved: String? {
        switch self {
        case .none: nil
        case .all: Self.everyDesktop
        case .only(let id): id
        }
    }
}

/// The desktops in Mission Control's order.
public struct DesktopList: Equatable, Sendable {
    public let ids: [String]
    /// Nil while a full-screen app is showing.
    public let current: String?

    public init(ids: [String], current: String?) {
        self.ids = ids
        self.current = current
    }

    /// The menu items for an app. A single desktop leaves nothing to choose.
    ///
    /// All desktops is a setting of whole apps, so a browser profile can only turn it off.
    public func choices(for pin: DesktopPin, isProfile: Bool = false) -> [DesktopChoice] {
        guard ids.count > 1 else { return [] }
        var choices: [DesktopChoice] = []
        if let current, pin != .only(current) {
            choices.append(DesktopChoice(title: "Pin to This Desktop", pin: .only(current)))
        }
        if case .only(let id) = pin, let index = ids.firstIndex(of: id) {
            let name = id == current ? "This Desktop" : "Desktop \(index + 1)"
            choices.append(DesktopChoice(title: "Unpin from \(name)", pin: .none))
        }
        if !isProfile || pin == .all {
            choices.append(DesktopChoice(title: "Show on All Desktops", pin: pin == .all ? .none : .all, isChecked: pin == .all))
        }
        return choices
    }
}

public struct DesktopChoice: Equatable, Sendable {
    public let title: String
    /// What choosing the item sets.
    public let pin: DesktopPin
    public let isChecked: Bool

    public init(title: String, pin: DesktopPin, isChecked: Bool = false) {
        self.title = title
        self.pin = pin
        self.isChecked = isChecked
    }
}
