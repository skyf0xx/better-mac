import AppKit
import ApplicationServices

/// Reads the trackpad, and opens and fills in the path box of open and save dialogs shown by a second copy of itself.
@main
struct Probe {
    struct Failure: Error {}
    typealias Frame = @convention(c) (UnsafeRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    static let library = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
    static let g: CGKeyCode = 5, returnKey: CGKeyCode = 36, escape: CGKeyCode = 53

    @MainActor static func main() async throws {
        setvbuf(stdout, nil, _IONBF, 0)
        if let kind = CommandLine.arguments.dropFirst().first { return showDialog(kind) }
        _ = NSApplication.shared
        try checkTrackpad()
        try check(AXIsProcessTrusted(), "Accessibility is granted to the program running this probe")
        let previous = NSWorkspace.shared.frontmostApplication
        defer { previous?.activate() }
        for kind in ["open-panel", "save-panel"] { try await checkDialog(kind) }
        print("probe passed")
    }

    // MARK: Trackpad

    @MainActor static func checkTrackpad() throws {
        let handle = try unwrap(dlopen(library, RTLD_LAZY), "MultitouchSupport loads")
        func symbol<T>(_ name: String, _ type: T.Type) throws -> T { unsafeBitCast(try unwrap(dlsym(handle, name), name), to: type) }
        let list = try symbol("MTDeviceCreateList", (@convention(c) () -> Unmanaged<CFArray>?).self)
        let register = try symbol("MTRegisterContactFrameCallback", (@convention(c) (AnyObject, Frame) -> Void).self)
        let unregister = try symbol("MTUnregisterContactFrameCallback", (@convention(c) (AnyObject, Frame) -> Void).self)
        let start = try symbol("MTDeviceStart", (@convention(c) (AnyObject, Int32) -> Int32).self)
        let stop = try symbol("MTDeviceStop", (@convention(c) (AnyObject) -> Int32).self)
        let isRunning = try symbol("MTDeviceIsRunning", (@convention(c) (AnyObject) -> Bool).self)
        let devices = try unwrap(list(), "the device list exists").takeRetainedValue() as [AnyObject]
        try check(!devices.isEmpty, "a trackpad is found")
        let ignore: Frame = { _, _, _, _, _ in 0 }
        for device in devices {
            register(device, ignore)
            try check(start(device, 0) == 0 && isRunning(device), "the trackpad reports touches without a new permission")
            unregister(device, ignore)
            _ = stop(device)
        }
    }

    // MARK: Dialogs

    /// The second copy: an ordinary app with one dialog.
    @MainActor static func showDialog(_ kind: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let panel = kind == "open-panel" ? NSOpenPanel() : NSSavePanel()
        panel.directoryURL = URL(filePath: "/Library")
        DispatchQueue.main.async {
            app.activate(ignoringOtherApps: true)
            panel.begin { _ in exit(0) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { exit(1) }
        app.run()
    }

    @MainActor static func checkDialog(_ kind: String) async throws {
        let other = Process()
        other.executableURL = URL(filePath: CommandLine.arguments[0])
        other.arguments = [kind]
        try other.run()
        defer { other.terminate() }
        let app = AXUIElementCreateApplication(other.processIdentifier)
        func window() -> AXUIElement? { element(app, kAXFocusedWindowAttribute) }
        func identifier() -> String { window().map { text($0, kAXIdentifierAttribute) } ?? "none" }
        try check(await until(8) { identifier() == kind }, "\(kind): the focused window says what it is, found \(identifier())")
        try check(
            await until { NSWorkspace.shared.frontmostApplication?.processIdentifier == other.processIdentifier }, "\(kind): its app is in front"
        )
        press(g, [.maskCommand, .maskShift])
        try check(await until { identifier() == "GoToWindow" }, "\(kind): Shift-Command-G opens the path box, found \(identifier())")
        func field() -> AXUIElement? {
            element(app, kAXFocusedUIElementAttribute).flatMap { text($0, kAXIdentifierAttribute) == "PathTextField" ? $0 : nil }
        }
        try check(await until { field() != nil }, "\(kind): the path field has the keyboard")
        let path = "/System/Library/Fonts"
        try check(
            AXUIElementSetAttributeValue(field()!, kAXValueAttribute as CFString, path as CFString) == .success, "\(kind): the path can be filled in"
        )
        try await Task.sleep(for: .milliseconds(400))
        try check(field().map { text($0, kAXValueAttribute) } == path, "\(kind): the path stays")
        press(returnKey)
        try check(await until { identifier() == kind }, "\(kind): Return closes the path box")
        try check(await until { window().map { shows("Fonts", in: $0) } == true }, "\(kind): the dialog shows the folder")
        press(escape)
        try check(await until { !other.isRunning }, "\(kind): the dialog closes")
    }

    /// The folder button of a dialog holds the folder's name.
    @MainActor static func shows(_ name: String, in root: AXUIElement, depth: Int = 0) -> Bool {
        if text(root, kAXRoleAttribute) == kAXPopUpButtonRole, text(root, kAXValueAttribute) == name { return true }
        guard depth < 8 else { return false }
        var children: CFTypeRef?
        AXUIElementCopyAttributeValue(root, kAXChildrenAttribute as CFString, &children)
        return (children as? [AXUIElement] ?? []).contains { shows(name, in: $0, depth: depth + 1) }
    }

    // MARK: Helpers

    @MainActor static func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, name as CFString, &value) == .success, let value else { return nil }
        return (value as! AXUIElement)
    }

    @MainActor static func text(_ element: AXUIElement, _ name: String) -> String {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, name as CFString, &value)
        return value as? String ?? ""
    }

    @MainActor static func press(_ key: CGKeyCode, _ flags: CGEventFlags = []) {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: isDown)
            event?.flags = flags
            event?.post(tap: .cgSessionEventTap)
            usleep(20_000)
        }
    }

    @MainActor static func until(_ seconds: Double = 4, _ condition: @MainActor () -> Bool) async -> Bool {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(30))
        }
        return condition()
    }

    static func check(_ condition: Bool, _ message: String) throws {
        print(condition ? "ok   \(message)" : "FAIL \(message)")
        if !condition { throw Failure() }
    }

    static func unwrap<T>(_ value: T?, _ message: String) throws -> T {
        guard let value else { print("FAIL \(message)"); throw Failure() }
        return value
    }
}
