import ServiceManagement

/// Starting this app at login.
@MainActor
public enum LoginItem {
    public static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Turns it on for the place the app is in now. macOS may still know an earlier place or name.
    public static func register() throws {
        if isOn { try SMAppService.mainApp.unregister() }
        try SMAppService.mainApp.register()
    }

    public static func setOn(_ on: Bool) throws {
        guard on != isOn else { return }
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
