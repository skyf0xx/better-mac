import AppKit
import DeskCore

/// Ties apps to desktops, as the Dock's "Assign To" menu does. Uses private macOS calls.
@MainActor
public enum Desktops {
    public enum Failure: LocalizedError {
        case notSaved

        public var errorDescription: String? { "macOS did not save the desktop for this app." }
    }

    private typealias Connection = @convention(c) () -> Int32
    private typealias AssignToSpace = @convention(c) (Int32, pid_t, UInt64) -> Int32
    private typealias AssignToAll = @convention(c) (Int32, pid_t) -> Int32

    private static let connection = PrivateSymbol.find("CGSMainConnectionID", as: Connection.self)
    private static let assignToSpace = PrivateSymbol.find("CGSProcessAssignToSpace", as: AssignToSpace.self)
    private static let assignToAll = PrivateSymbol.find("CGSProcessAssignToAllSpaces", as: AssignToAll.self)
    private static let desktopType = 0
    private static let noSpace: UInt64 = 0

    /// Where macOS keeps the Dock's own assignments.
    public static let systemDomain = "com.apple.spaces"
    private static let pinsKey = "app-bindings" as CFString

    /// Empty when this version of macOS lacks the calls, which leaves nothing to offer.
    public static func list() -> DesktopList {
        guard connection != nil, assignToSpace != nil, assignToAll != nil else { return DesktopList(ids: [], current: nil) }
        return list(FullScreenSpace.displays(), mainDisplay: FullScreenSpace.mainDisplayID())
    }

    static func list(_ displays: [[String: Any]], mainDisplay: String?) -> DesktopList {
        let current = FullScreenSpace.currentSpace(displays, mainDisplay: mainDisplay).flatMap { desktops([$0]).first }
        return DesktopList(ids: spaces(displays).map(\.id), current: current?.id)
    }

    public static func pin(of bundleID: String, domain: String = systemDomain) -> DesktopPin {
        CFPreferencesAppSynchronize(domain as CFString)
        let saved = CFPreferencesCopyAppValue(pinsKey, domain as CFString) as? [String: String]
        return DesktopPin(saved: saved?[key(bundleID)], desktops: list())
    }

    public static func save(_ pin: DesktopPin, for bundleID: String, domain: String = systemDomain) throws {
        CFPreferencesAppSynchronize(domain as CFString)
        let old = CFPreferencesCopyAppValue(pinsKey, domain as CFString)
        // Saving over a form this app does not know would lose the user's other assignments.
        guard var pins = old == nil ? [:] : old as? [String: String] else { throw Failure.notSaved }
        pins[key(bundleID)] = pin.saved
        CFPreferencesSetAppValue(pinsKey, pins as CFDictionary, domain as CFString)
        guard CFPreferencesAppSynchronize(domain as CFString) else { throw Failure.notSaved }
    }

    /// Moves the app's windows, and decides where its new ones open. Without a pin, existing windows stay where they are.
    public static func apply(_ pin: DesktopPin, to process: pid_t) {
        guard let connection, let assignToSpace, let assignToAll else { return }
        switch pin {
        case .none: _ = assignToSpace(connection(), process, noSpace)
        case .all: _ = assignToAll(connection(), process)
        case .only(let id):
            guard let space = spaces(FullScreenSpace.displays()).first(where: { $0.id == id }) else { return }
            _ = assignToSpace(connection(), process, space.number)
        }
    }

    private static func spaces(_ displays: [[String: Any]]) -> [(id: String, number: UInt64)] {
        desktops(displays.flatMap { $0["Spaces"] as? [[String: Any]] ?? [] })
    }

    private static func desktops(_ spaces: [[String: Any]]) -> [(id: String, number: UInt64)] {
        spaces.compactMap { space in
            guard space["type"] as? Int == desktopType, let id = space["uuid"] as? String,
                  let number = space["id64"] as? NSNumber else { return nil }
            return (id, number.uint64Value)
        }
    }

    /// macOS saves bundle identifiers in lower case.
    private static func key(_ bundleID: String) -> String { bundleID.lowercased() }
}
