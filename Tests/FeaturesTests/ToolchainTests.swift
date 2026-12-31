import Testing
@testable import DeskFeatures

@Test func featuresTargetLoads() {
    #expect(String(describing: DeskFeaturesModule.self) == "DeskFeaturesModule")
}
