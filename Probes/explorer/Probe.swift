import AppKit
import CoreServices
import UniformTypeIdentifiers

/// Checks live folder updates, drive removal, large folders, and folder requests from other apps.
@main
struct Probe {
    struct Failure: Error {}

    @MainActor static func main() async throws {
        setvbuf(stdout, nil, _IONBF, 0)
        let arguments = CommandLine.arguments
        if let log = Bundle.main.object(forInfoDictionaryKey: "ProbeLog") as? String { receive(log) }
        if arguments.contains("--reveal") {
            NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: arguments[2])])
            try await Task.sleep(for: .seconds(1))
            return
        }
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: "probe-\(UUID().uuidString.prefix(8))")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try await liveUpdates(root)
        try largeFolder(root)
        try await driveRemoval(root)
        try await requestsFromOtherApps(root)
        print("probe passed")
    }

    @MainActor static var changes = 0

    @MainActor static func liveUpdates(_ root: URL) async throws {
        let folder = root.appending(path: "watched")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stream = FSEventStreamCreate(
            nil, { _, _, _, _, _, _ in MainActor.assumeIsolated { Probe.changes += 1 } }, nil, [folder.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.1, FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer)
        )!
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        defer { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream) }
        try await Task.sleep(for: .milliseconds(500))
        changes = 0
        let began = ContinuousClock.now
        try Data("x".utf8).write(to: folder.appending(path: "new.txt"))
        try check(await until { changes > 0 }, "a new file is reported after \(ContinuousClock.now - began)")
    }

    static func largeFolder(_ root: URL) throws {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isHiddenKey, .fileSizeKey, .contentModificationDateKey, .contentTypeKey, .localizedNameKey]
        let folder = root.appending(path: "large")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for number in 0..<5000 {
            let type = ["txt", "png", "pdf", "swift"][number % 4]
            FileManager.default.createFile(atPath: folder.appending(path: "file \(number).\(type)").path, contents: nil)
        }
        let began = ContinuousClock.now
        let items = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)
        for item in items { _ = try item.resourceValues(forKeys: Set(keys)).contentType?.localizedDescription }
        let took = ContinuousClock.now - began
        try check(took < .seconds(2), "\(items.count) files are read with details in \(took)")
    }

    @MainActor static var unmounted: [String] = []

    @MainActor static func driveRemoval(_ root: URL) async throws {
        let name = root.lastPathComponent
        let image = root.appending(path: "disk.dmg").path
        try run("/usr/bin/hdiutil", ["create", "-size", "4m", "-fs", "HFS+", "-volname", name, "-quiet", image])
        try run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-quiet", image])
        let volume = URL(filePath: "/Volumes/\(name)")
        let mounted = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsBrowsableKey]) ?? []
        try check(mounted.contains { $0.path == volume.path }, "a new drive is listed")
        let token = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { note in
            let path = (note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL)?.path ?? ""
            MainActor.assumeIsolated { unmounted.append(path) }
        }
        defer { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        try run("/usr/bin/hdiutil", ["detach", "-quiet", volume.path])
        try check(await until { !unmounted.isEmpty }, "removing the drive is reported, as \(unmounted == [volume.path] ? "its path" : "\(unmounted)")")
    }

    @MainActor static func requestsFromOtherApps(_ root: URL) async throws {
        let finder = URL(filePath: "/System/Library/CoreServices/Finder.app")
        let handler = NSWorkspace.shared.urlForApplication(toOpen: .folder)
        print("note: folders open in \(handler?.lastPathComponent ?? "nothing"), Finder: \(handler?.path == finder.path)")

        // macOS ignores apps in temporary folders when it looks one up by identifier.
        let home = URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "build/\(root.lastPathComponent)")
        defer { try? FileManager.default.removeItem(at: home) }
        let id = "local.macdesktop.probe-viewer", app = home.appending(path: "Viewer.app"), log = root.appending(path: "events.txt")
        try FileManager.default.createDirectory(at: app.appending(path: "Contents/MacOS"), withIntermediateDirectories: true)
        try FileManager.default.copyItem(atPath: CommandLine.arguments[0], toPath: app.appending(path: "Contents/MacOS/Viewer").path)
        let info: [String: Any] = [
            "CFBundleIdentifier": id, "CFBundleExecutable": "Viewer", "CFBundlePackageType": "APPL", "ProbeLog": log.path, "LSUIElement": true,
            "CFBundleDocumentTypes": [["CFBundleTypeName": "Folder", "CFBundleTypeRole": "Viewer", "LSItemContentTypes": ["public.folder"], "LSHandlerRank": "Alternate"]],
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Contents/Info.plist"))
        try run("/usr/bin/codesign", ["--force", "--sign", "-", app.path])
        try check(LSRegisterURL(app as CFURL, true) == noErr, "a test file manager is registered")
        defer {
            NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.forceTerminate() }
            _ = try? run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", ["-u", app.path])
        }

        try check(await until { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil }, "macOS finds the test file manager")

        func received() -> String { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
        let file = root.appending(path: "watched/new.txt")
        // The argument sets the preferred file viewer for this one process only.
        try run(CommandLine.arguments[0], ["--reveal", file.path, "-NSFileViewer", id])
        let revealed = await until { received().contains("new.txt") }
        print("note: showing a file in the preferred viewer sent: \(received().split(separator: "\n").joined(separator: " | "))")
        try check(revealed, "“Show in Finder” reaches another file manager set as NSFileViewer")

        try? FileManager.default.removeItem(at: log)
        try await NSWorkspace.shared.open([root.appending(path: "watched")], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        try check(await until { received().contains("watched") }, "a folder opened with the app arrives: \(received().split(separator: "\n").joined(separator: " | "))")
    }

    /// Runs as the test file manager and writes down every request it gets.
    @MainActor static func receive(_ log: String) -> Never {
        final class Receiver: NSObject, NSApplicationDelegate {
            let log: String
            init(_ log: String) { self.log = log }

            func note(_ line: String) {
                let old = (try? String(contentsOfFile: log, encoding: .utf8)) ?? ""
                try? (old + line + "\n").write(toFile: log, atomically: true, encoding: .utf8)
            }

            func applicationWillFinishLaunching(_ notification: Notification) {
                NSAppleEventManager.shared().setEventHandler(
                    self, andSelector: #selector(reveal(_:reply:)), forEventClass: AEEventClass(kAEMiscStandards), andEventID: AEEventID(kAEMakeObjectsVisible)
                )
            }

            func application(_ application: NSApplication, open urls: [URL]) { note("open \(urls.map(\.path))") }

            @objc func reveal(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
                let list = event.paramDescriptor(forKeyword: keyDirectObject)
                let count = list?.numberOfItems ?? 0
                let paths = count > 0 ? (1...count).compactMap { list?.atIndex($0)?.fileURLValue?.path } : [list?.fileURLValue?.path ?? "\(event)"]
                note("reveal \(paths)")
            }
        }
        let receiver = Receiver(log)
        NSApplication.shared.delegate = receiver
        NSApplication.shared.run()
        exit(0)
    }

    static func run(_ tool: String, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        try process.run()
        process.waitUntilExit()
        try check(process.terminationStatus == 0, "\(URL(filePath: tool).lastPathComponent) \(arguments.first ?? "") runs")
    }

    @MainActor static func until(_ condition: () -> Bool) async -> Bool {
        for _ in 0..<250 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }

    static func check(_ condition: Bool, _ message: String) throws {
        print(condition ? "ok: \(message)" : "FAILED: \(message)")
        if !condition { throw Failure() }
    }
}
