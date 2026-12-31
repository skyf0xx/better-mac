import AppKit
import DeskCore
import Testing
@testable import DeskSystem

@MainActor
struct ScreenOrderTests {
    @Test func listsAWindowOnceAndInFrontOrder() async throws {
        _ = NSApplication.shared
        func window(_ x: CGFloat) -> NSWindow {
            let window = NSWindow(contentRect: NSRect(x: x, y: 200, width: 60, height: 60), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0.02
            window.orderFrontRegardless()
            return window
        }
        let back = window(100), front = window(110)
        defer { back.close(); front.close() }
        try await Task.sleep(for: .milliseconds(200))
        let order = ScreenOrder.frontToBack()
        #expect(Set(order).count == order.count)
        let frontIndex = try #require(order.firstIndex(of: WindowID(CGWindowID(front.windowNumber))))
        let backIndex = try #require(order.firstIndex(of: WindowID(CGWindowID(back.windowNumber))))
        #expect(frontIndex < backIndex)
    }
}
