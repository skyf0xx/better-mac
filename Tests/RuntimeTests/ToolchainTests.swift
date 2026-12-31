import Testing
@testable import DeskRuntime

@Test func runtimeTargetLoads() {
    #expect(String(describing: DeskRuntimeModule.self) == "DeskRuntimeModule")
}
