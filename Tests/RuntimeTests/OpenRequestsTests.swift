import Foundation
import Testing
@testable import DeskRuntime

@MainActor
struct OpenRequestsTests {
    @Test func requestsWaitForAHandlerAndArriveOnce() {
        let requests = OpenRequests()
        requests.receive([URL(filePath: "/a")])
        #expect(requests.hasWaiting)
        var received: [String] = []
        requests.handler = { received += $0.map(\.path) }
        requests.receive([URL(filePath: "/b")])
        #expect(received == ["/a", "/b"])
        #expect(!requests.hasWaiting)
    }
}
