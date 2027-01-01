import ApplicationServices
import DeskCore

/// Finds windows on Spaces that are not showing, which an app's own window list leaves out.
@MainActor
enum DistantWindows {
    private typealias Create = @convention(c) (CFData) -> Unmanaged<AXUIElement>?
    private static let create = PrivateSymbol.find("_AXUIElementCreateWithRemoteToken", as: Create.self)
    /// Apps number their elements from zero. The numbers of new windows grow the longer an app runs.
    private static let searchLimit: UInt64 = 3000
    private static let timeLimit = Duration.milliseconds(100)

    static func find(_ wanted: Set<WindowID>, of pid: pid_t) -> [AppWindow] {
        guard let create, !wanted.isEmpty else { return [] }
        var found: [AppWindow] = []
        let clock = ContinuousClock()
        let deadline = clock.now + timeLimit
        for number in 0..<searchLimit where found.count < wanted.count && clock.now < deadline {
            guard let raw = create(token(pid: pid, element: number) as CFData)?.takeRetainedValue(),
                  let window = AppWindow(AccessibilityElement(raw)), wanted.contains(window.id),
                  !found.contains(where: { $0.id == window.id }) else { continue }
            found.append(window)
        }
        return found
    }

    /// The layout macOS uses: process, zero, the letters "coco", then the element number.
    private static func token(pid: pid_t, element: UInt64) -> Data {
        var data = Data()
        withUnsafeBytes(of: pid) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: Int32(0)) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: Int32(0x636f_636f)) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: element) { data.append(contentsOf: $0) }
        return data
    }
}
