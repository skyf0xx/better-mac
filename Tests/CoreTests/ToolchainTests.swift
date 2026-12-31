import Testing
@testable import DeskCore

@Test func coreTargetLoads() {
    #expect(String(describing: DeskCoreModule.self) == "DeskCoreModule")
}
