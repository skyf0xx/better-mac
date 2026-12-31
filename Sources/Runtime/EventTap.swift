import ApplicationServices
import CoreGraphics

public enum EventTapError: Error {
    /// macOS refused the tap, normally because Accessibility is not granted.
    case creationRefused
}

/// The only system-wide input tap in the product.
///
/// Handlers run on the main thread and hold up every click and key press until they return, so they must be quick.
@MainActor
public final class EventTap {
    private static let types: [CGEventType] = [
        .leftMouseDown, .leftMouseUp, .leftMouseDragged, .keyDown, .keyUp, .flagsChanged,
    ]
    /// Limits how long a frozen app can stall an Accessibility call made by a handler.
    private static let accessibilityTimeout: Float = 0.25

    private let router = EventRouter()
    private var port: CFMachPort?
    private var source: CFRunLoopSource?

    public init() {}

    /// Installs the tap on first use.
    public func subscribe(to types: [CGEventType], handler: @escaping EventRouter.Handler) throws -> EventSubscription {
        precondition(types.allSatisfy(Self.types.contains), "EventTap does not listen for this event type")
        try install()
        return router.subscribe(to: types, handler: handler)
    }

    /// Removes the tap with its last subscriber.
    public func unsubscribe(_ subscription: EventSubscription) {
        router.unsubscribe(subscription)
        if router.isEmpty { remove() }
    }

    /// Posts an event that this product's own handlers ignore.
    public func post(_ event: CGEvent) {
        event.setIntegerValueField(.eventSourceUserData, value: EventRouter.syntheticMarker)
        event.post(tap: .cgSessionEventTap)
    }

    private func install() throws {
        guard port == nil else { return }
        let mask = Self.types.reduce(CGEventMask(0)) { $0 | (1 << CGEventMask($1.rawValue)) }
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: eventTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { throw EventTapError.creationRefused }
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), Self.accessibilityTimeout)
        let source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.port = port
        self.source = source
    }

    private func remove() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
    }

    fileprivate func receive(_ type: CGEventType, _ event: CGEvent) -> EventDecision {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
            return .pass
        }
        return router.route(type, event)
    }
}

private func eventTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    nonisolated(unsafe) let event = event
    nonisolated(unsafe) let owner = userInfo
    let consumed = MainActor.assumeIsolated {
        let tap = Unmanaged<EventTap>.fromOpaque(owner).takeUnretainedValue()
        if case .consume = tap.receive(type, event) { return true }
        return false
    }
    return consumed ? nil : Unmanaged.passUnretained(event)
}
