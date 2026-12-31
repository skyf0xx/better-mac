import AppKit
import ApplicationServices
import Foundation
import Testing
@testable import DeskSystem

/// A small separate app with one visible window and one it never shows.
@MainActor
final class WindowFixture {
    private static let source = """
    import AppKit
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    func make(_ x: Double) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: x, y: 300, width: 420, height: 240),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 400, height: 200)
        window.collectionBehavior = .fullScreenPrimary
        return window
    }
    let hidden = make(900)
    let shown = make(300)
    shown.level = .normal
    shown.orderFrontRegardless()
    app.run()
    """

    private let process = Process()
    private let directory: URL
    let app: AccessibilityElement
    let window: AppWindow

    var pid: pid_t { process.processIdentifier }

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "fixture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let main = directory.appending(path: "main.swift")
        try Self.source.write(to: main, atomically: true, encoding: .utf8)
        let binary = directory.appending(path: "fixture")
        let compiler = Process()
        compiler.executableURL = URL(filePath: "/usr/bin/xcrun")
        compiler.arguments = ["swiftc", main.path, "-o", binary.path]
        try compiler.run()
        compiler.waitUntilExit()
        try #require(compiler.terminationStatus == 0)

        process.executableURL = binary
        try process.run()
        let app = AccessibilityElement.app(process.processIdentifier)
        self.app = app
        var found: AppWindow?
        for _ in 0..<50 where found == nil {
            usleep(100_000)
            found = app.elements(kAXWindowsAttribute).first.flatMap { AppWindow($0) }
        }
        guard let found else {
            process.terminate()
            throw Missing()
        }
        window = found
    }

    struct Missing: Error {}

    func stop() {
        process.terminate()
        try? FileManager.default.removeItem(at: directory)
    }
}
