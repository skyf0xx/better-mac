/// Where the running app is.
public enum InstallPlace: Equatable, Sendable {
    case applications
    /// The disk image, or the hidden read-only place macOS runs some downloaded apps from.
    case diskImage
    case elsewhere

    public init(appPath: String, home: String) {
        self = if appPath.hasPrefix("/Volumes/") || appPath.contains("/AppTranslocation/") {
            .diskImage
        } else if ["/Applications/", "\(home)/Applications/"].contains(where: appPath.hasPrefix) {
            .applications
        } else {
            .elsewhere
        }
    }
}

/// What a launch does before the features matter.
public struct SetupPlan: Equatable, Sendable {
    /// Offer to copy the app to Applications, and run nothing else.
    public let offersInstall: Bool
    /// Start at login, make Explorer the file manager and pin it. Done once, so later choices of the user stay.
    public let configures: Bool
    public let showsWindow: Bool

    /// - Parameter runsInPlace: true for a developer's copy that must not touch the Mac's settings.
    public init(place: InstallPlace, runsInPlace: Bool, wasConfigured: Bool, hasAccessibility: Bool) {
        offersInstall = place != .applications && !runsInPlace
        configures = place == .applications && !wasConfigured
        showsWindow = !offersInstall && (configures || !hasAccessibility)
    }
}
