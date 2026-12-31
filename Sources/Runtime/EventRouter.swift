import CoreGraphics

public enum EventDecision {
    case pass
    case consume
}

public struct EventSubscription: Hashable, Sendable {
    let id: Int
}

/// Offers each input event to subscribers in order until one consumes it.
@MainActor
public final class EventRouter {
    public typealias Handler = @MainActor (CGEventType, CGEvent) -> EventDecision

    /// Marks events this product posts, so its own subscribers skip them.
    public static let syntheticMarker: Int64 = 0x4D44_534B

    private struct Subscriber {
        let id: Int
        let types: Set<UInt32>
        let handler: Handler
    }

    private var subscribers: [Subscriber] = []
    private var nextID = 0

    public init() {}

    public var isEmpty: Bool { subscribers.isEmpty }

    public func subscribe(to types: [CGEventType], handler: @escaping Handler) -> EventSubscription {
        nextID += 1
        subscribers.append(Subscriber(id: nextID, types: Set(types.map(\.rawValue)), handler: handler))
        return EventSubscription(id: nextID)
    }

    public func unsubscribe(_ subscription: EventSubscription) {
        subscribers.removeAll { $0.id == subscription.id }
    }

    public func route(_ type: CGEventType, _ event: CGEvent) -> EventDecision {
        guard event.getIntegerValueField(.eventSourceUserData) != Self.syntheticMarker else { return .pass }
        for subscriber in subscribers where subscriber.types.contains(type.rawValue) {
            if case .consume = subscriber.handler(type, event) { return .consume }
        }
        return .pass
    }
}
