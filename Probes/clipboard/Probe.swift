import AppKit
import ApplicationServices

/// Moves a throwaway file between two temporary folders in the real Finder.
@main
struct Probe {
    struct Failure: Error {}
    static let c: CGKeyCode = 8, v: CGKeyCode = 9, returnKey: CGKeyCode = 36, escape: CGKeyCode = 53

    @MainActor static func main() async throws {
        setvbuf(stdout, nil, _IONBF, 0)
        _ = NSApplication.shared
        try check(AXIsProcessTrusted(), "Accessibility is granted to the program running this probe")
        let finder = try unwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first, "Finder is running")
        let name = "probe-\(UUID().uuidString.prefix(8))"
        let root = FileManager.default.temporaryDirectory.appending(path: name)
        let from = root.appending(path: "\(name)-from"), to = root.appending(path: "\(name)-to")
        for folder in [from, to] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let file = from.appending(path: "moved.txt")
        try Data("probe".utf8).write(to: file)

        let pasteboard = NSPasteboard.general
        let saved = (pasteboard.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for type in item.types { if let data = item.data(forType: type) { copy.setData(data, forType: type) } }
            return copy
        }
        let previous = NSWorkspace.shared.frontmostApplication
        do {
            try await exercise(finder.processIdentifier, file: file, from: from, to: to)
        } catch {
            await cleanUp(finder.processIdentifier, name, root, saved, previous)
            throw error
        }
        await cleanUp(finder.processIdentifier, name, root, saved, previous)
        print("probe passed")
    }

    @MainActor static func exercise(_ finder: pid_t, file: URL, from: URL, to: URL) async throws {
        try tellFinder("reveal POSIX file \"\(file.path)\"")
        try check(await until { windowTitle(finder) == from.lastPathComponent }, "Finder shows the source folder, found \(windowTitle(finder) ?? "none"), focus \(focused()?.role ?? "none")")
        try await Task.sleep(for: .milliseconds(500))
        let focus = focused()
        try check(focus?.pid == finder, "the system-wide focus belongs to Finder, role \(focus?.role ?? "none")")
        try check(!isText(focus?.role), "a selected file is not text focus")

        press(returnKey)
        try check(await until { isText(focused()?.role) }, "renaming a file is text focus, role \(focused()?.role ?? "none")")
        press(escape)
        try check(await until { !isText(focused()?.role) }, "text focus ends with the rename")

        let pasteboard = NSPasteboard.general
        let before = pasteboard.changeCount
        let clock = ContinuousClock(), began = clock.now
        press(c, .maskCommand)
        try check(await until { pasteboard.changeCount != before }, "Finder copies the file (Command X blocks Finder's shortcuts for posted keys, so it must not be running)")
        let took = clock.now - began, first = pasteboard.changeCount
        try await Task.sleep(for: .seconds(1))
        print("note: copied after \(took); change count \(before) -> \(first) -> \(pasteboard.changeCount)")
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        try check(urls.map(\.lastPathComponent) == ["moved.txt"], "the pasteboard holds the file")
        try check(FileManager.default.fileExists(atPath: file.path), "the file stays in place until the paste")

        try tellFinder("open POSIX file \"\(to.path)\"")
        try check(await until { windowTitle(finder) == to.lastPathComponent }, "Finder shows the destination folder")
        try await Task.sleep(for: .milliseconds(500))
        print("note: focus in an empty folder: \(focused()?.role ?? "none")")
        let count = pasteboard.changeCount
        press(v, [.maskCommand, .maskAlternate])
        let moved = to.appending(path: "moved.txt").path
        try check(await until { FileManager.default.fileExists(atPath: moved) && !FileManager.default.fileExists(atPath: file.path) },
                  "Command-Option-V moves the file")
        print("note: change count across the move: \(count) -> \(pasteboard.changeCount)")
    }

    @MainActor static func cleanUp(_ finder: pid_t, _ name: String, _ root: URL, _ saved: [NSPasteboardItem], _ previous: NSRunningApplication?) async {
        for window in value(AXUIElementCreateApplication(finder), "AXWindows") as? [AXUIElement] ?? [] {
            guard (value(window, "AXTitle") as? String)?.hasPrefix(name) == true, let button = value(window, "AXCloseButton") else { continue }
            AXUIElementPerformAction(button as! AXUIElement, "AXPress" as CFString)
        }
        try? FileManager.default.removeItem(at: root)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects(saved)
        previous?.activate()
        try? await Task.sleep(for: .milliseconds(300))
    }

    /// Another app may be the default file viewer, so the requests go to Finder by name.
    static func tellFinder(_ command: String) throws {
        let script = Process()
        script.executableURL = URL(filePath: "/usr/bin/osascript")
        script.arguments = ["-e", "tell application \"Finder\"", "-e", command, "-e", "activate", "-e", "end tell"]
        script.standardOutput = FileHandle.nullDevice
        try script.run()
        script.waitUntilExit()
        try check(script.terminationStatus == 0, "Finder accepts the request")
    }

    static func press(_ key: CGKeyCode, _ flags: CGEventFlags = []) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cgSessionEventTap)
        }
    }

    static func focused() -> (pid: pid_t, role: String)? {
        guard let element = value(AXUIElementCreateSystemWide(), "AXFocusedUIElement") else { return nil }
        let raw = element as! AXUIElement
        var pid: pid_t = 0
        AXUIElementGetPid(raw, &pid)
        return (pid, value(raw, "AXRole") as? String ?? "none")
    }

    static func isText(_ role: String?) -> Bool { role == "AXTextField" || role == "AXTextArea" }

    static func windowTitle(_ pid: pid_t) -> String? {
        // NSWorkspace does not refresh the front app in a program without a running event loop.
        guard focused()?.pid == pid, let window = value(AXUIElementCreateApplication(pid), "AXFocusedWindow") else { return nil }
        return value(window as! AXUIElement, "AXTitle") as? String
    }

    static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var result: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success ? result : nil
    }

    @MainActor static func until(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<150 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    static func unwrap<T>(_ value: T?, _ message: String) throws -> T {
        try check(value != nil, message)
        return value!
    }

    static func check(_ condition: Bool, _ message: String) throws {
        print(condition ? "ok: \(message)" : "FAILED: \(message)")
        if !condition { throw Failure() }
    }
}
