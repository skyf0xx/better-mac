import Foundation

/// Files and folders other apps asked this app to open. Holds them until a feature is ready.
@MainActor
public final class OpenRequests {
    private var waiting: [URL] = []

    public var handler: (([URL]) -> Void)? {
        didSet { deliver() }
    }

    public init() {}

    public var hasWaiting: Bool { !waiting.isEmpty }

    public func receive(_ urls: [URL]) {
        waiting += urls
        deliver()
    }

    private func deliver() {
        guard let handler, !waiting.isEmpty else { return }
        let urls = waiting
        waiting = []
        handler(urls)
    }
}
