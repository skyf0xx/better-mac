/// The locations one pane has shown.
public struct BrowserHistory: Equatable, Sendable {
    public private(set) var current: ExplorerLocation
    private var past: [ExplorerLocation] = []
    private var future: [ExplorerLocation] = []

    public init(_ location: ExplorerLocation) {
        current = location
    }

    public var canGoBack: Bool { !past.isEmpty }
    public var canGoForward: Bool { !future.isEmpty }

    public mutating func visit(_ location: ExplorerLocation) {
        guard location != current else { return }
        past.append(current)
        future.removeAll()
        current = location
    }

    public mutating func goBack() {
        guard let location = past.popLast() else { return }
        future.append(current)
        current = location
    }

    public mutating func goForward() {
        guard let location = future.popLast() else { return }
        past.append(current)
        current = location
    }
}
