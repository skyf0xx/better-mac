import CoreGraphics
import Testing
@testable import DeskRuntime

@MainActor
struct EventRouterTests {
    private func key() throws -> CGEvent {
        try #require(CGEvent(keyboardEventSource: nil, virtualKey: 7, keyDown: true))
    }

    @Test func consumingStopsLaterSubscribers() throws {
        let router = EventRouter()
        var seen: [String] = []
        _ = router.subscribe(to: [.keyDown]) { _, _ in seen.append("first"); return .consume }
        _ = router.subscribe(to: [.keyDown]) { _, _ in seen.append("second"); return .pass }
        #expect(router.route(.keyDown, try key()) == .consume)
        #expect(seen == ["first"])
    }

    @Test func subscribersOnlySeeTheirEventTypes() throws {
        let router = EventRouter()
        var calls = 0
        _ = router.subscribe(to: [.leftMouseDown]) { _, _ in calls += 1; return .consume }
        #expect(router.route(.keyDown, try key()) == .pass)
        #expect(calls == 0)
    }

    @Test func ownEventsAreIgnored() throws {
        let router = EventRouter()
        _ = router.subscribe(to: [.keyDown]) { _, _ in .consume }
        let event = try key()
        event.setIntegerValueField(.eventSourceUserData, value: EventRouter.syntheticMarker)
        #expect(router.route(.keyDown, event) == .pass)
    }

    @Test func unsubscribingStopsDelivery() throws {
        let router = EventRouter()
        let subscription = router.subscribe(to: [.keyDown]) { _, _ in .consume }
        router.unsubscribe(subscription)
        #expect(router.isEmpty)
        #expect(router.route(.keyDown, try key()) == .pass)
    }
}
