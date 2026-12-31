import ServiceManagement

/// Starting this app at login.
@MainActor
public enum LoginItem {
    public static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    public static func setOn(_ on: Bool) throws {
        guard on != isOn else { return }
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }
}
