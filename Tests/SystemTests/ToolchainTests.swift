import Testing
@testable import DeskSystem

@Test func systemTargetLoads() {
    #expect(String(describing: DeskSystemModule.self) == "DeskSystemModule")
}
