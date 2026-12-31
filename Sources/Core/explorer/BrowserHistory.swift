import Foundation

/// The folders one pane has shown.
public struct BrowserHistory: Equatable, Sendable {
    public private(set) var current: URL
    private var past: [URL] = []
    private var future: [URL] = []

    public init(_ folder: URL) {
        current = folder
    }

    public var canGoBack: Bool { !past.isEmpty }
    public var canGoForward: Bool { !future.isEmpty }

    public mutating func visit(_ folder: URL) {
        guard folder.path != current.path else { return }
        past.append(current)
        future.removeAll()
        current = folder
    }

    public mutating func goBack() {
        guard let folder = past.popLast() else { return }
        future.append(current)
        current = folder
    }

    public mutating func goForward() {
        guard let folder = future.popLast() else { return }
        past.append(current)
        current = folder
    }
}
