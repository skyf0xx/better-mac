import Foundation

/// Asks Explorer, which is another process, to turn the address bar of its key window into selected text.
public struct AddressRequest: Sendable {
    private let name: Notification.Name

    public init() {
        self.init(name: "local.macdesktop.explorer.editAddress")
    }

    init(name: String) {
        self.name = Notification.Name(name)
    }

    public func send() {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
    }

    /// - Returns: a token for `stopObserving`.
    @MainActor
    public func observe(_ handler: @escaping @MainActor () -> Void) -> any NSObjectProtocol {
        DistributedNotificationCenter.default().addObserver(forName: name, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { handler() }
        }
    }

    public func stopObserving(_ token: any NSObjectProtocol) {
        DistributedNotificationCenter.default().removeObserver(token)
    }
}
