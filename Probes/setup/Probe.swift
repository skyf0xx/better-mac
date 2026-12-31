import AppKit
import ServiceManagement

/// Checks that an app inside another app can be found and opened, and that a second copy of a running app starts.
/// Works in build/, because macOS does not look up apps in temporary folders.
@main
struct Probe {
    struct Failure: Error {}
    static let outerID = "local.macdesktop.probe.outer", innerID = "local.macdesktop.probe.inner"

    @MainActor static func main() async throws {
        setvbuf(stdout, nil, _IONBF, 0)
        if Bundle.main.bundleIdentifier?.hasPrefix("local.macdesktop.probe") == true { return sit() }
        let root = URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "build/setup-probe-\(UUID().uuidString.prefix(8))")
        var apps: [URL] = []
        defer {
            for id in [outerID, innerID] { NSRunningApplication.runningApplications(withBundleIdentifier: id).forEach { $0.forceTerminate() } }
            for app in apps { run("/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister", ["-u", app.path]) }
            try? FileManager.default.removeItem(at: root)
        }
        let first = root.appending(path: "one/Outer.app"), second = root.appending(path: "two/Outer.app")
        let inner = first.appending(path: "Contents/Applications/Inner.app")
        try make(first, id: outerID)
        try make(inner, id: innerID)
        try make(second, id: outerID)
        apps = [inner, first, second]
        for app in [inner, first] { try check(run("/usr/bin/codesign", ["--force", "--sign", "-", app.path]) == 0, "\(app.lastPathComponent) can be signed") }
        try check(run("/usr/bin/codesign", ["--verify", "--strict", "--deep", first.path]) == 0, "an app inside an app keeps both signatures valid")

        try check(LSRegisterURL(inner as CFURL, true) == noErr, "the inner app can be registered")
        try check(
            await until { NSWorkspace.shared.urlForApplication(withBundleIdentifier: innerID)?.resolvingSymlinksInPath().path == inner.resolvingSymlinksInPath().path },
            "the inner app is found by its identifier, found \(NSWorkspace.shared.urlForApplication(withBundleIdentifier: innerID)?.path ?? "none")"
        )
        _ = try await NSWorkspace.shared.openApplication(at: inner, configuration: NSWorkspace.OpenConfiguration())
        try check(await until { running(innerID).count == 1 }, "the inner app opens as an app of its own")

        run("/usr/bin/open", ["-g", first.path])
        try check(await until { running(outerID).count == 1 }, "the first copy runs")
        run("/usr/bin/open", ["-g", second.path])
        try check(await until { running(outerID).count == 2 }, "opening another copy starts it beside the running one, found \(running(outerID))")
        print("note: login item status of this program is \(SMAppService.mainApp.status.rawValue)")
        print("probe passed")
    }

    /// What the throwaway apps do.
    @MainActor static func sit() {
        NSApplication.shared.setActivationPolicy(.accessory)
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { exit(0) }
        NSApplication.shared.run()
    }

    static func make(_ app: URL, id: String) throws {
        let folder = app.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(filePath: CommandLine.arguments[0]), to: folder.appending(path: "main"))
        let info: [String: Any] = [
            "CFBundleIdentifier": id, "CFBundleExecutable": "main", "CFBundlePackageType": "APPL", "CFBundleName": id, "LSUIElement": true,
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appending(path: "Contents/Info.plist"))
    }

    @MainActor static func running(_ id: String) -> [String] {
        NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { !$0.isTerminated }.compactMap { $0.bundleURL?.path }
    }

    @discardableResult
    static func run(_ tool: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(filePath: tool)
        process.arguments = arguments
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return -1 }
        process.waitUntilExit()
        return process.terminationStatus
    }

    @MainActor static func until(_ seconds: Double = 6, _ condition: @MainActor () -> Bool) async -> Bool {
        let end = Date(timeIntervalSinceNow: seconds)
        while Date() < end {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return condition()
    }

    static func check(_ condition: Bool, _ message: String) throws {
        print(condition ? "ok   \(message)" : "FAIL \(message)")
        if !condition { throw Failure() }
    }
}
