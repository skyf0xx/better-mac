import Foundation
import Testing
@testable import DeskRuntime

@MainActor private var log: [String] = []

private struct StartFailure: Error {}

private final class PlainFeature: Feature {
    static let host = AppHost.shell
    init(context: AppContext) {}
    func start() { log.append("plain start") }
    func stop() { log.append("plain stop") }
}

private final class GuardedFeature: Feature {
    static let host = AppHost.shell
    static let requiredPermissions = [Permission.accessibility]
    init(context: AppContext) {}
    func start() { log.append("guarded start") }
    func stop() { log.append("guarded stop") }
}

private final class BrokenFeature: Feature {
    static let host = AppHost.shell
    init(context: AppContext) {}
    func start() throws { throw StartFailure() }
    func stop() { log.append("broken stop") }
}

private final class OtherAppFeature: Feature {
    static let host = AppHost.explorer
    init(context: AppContext) { log.append("other created") }
    func start() {}
    func stop() {}
}

@MainActor
@Suite(.serialized)
struct FeatureHostTests {
    private let context = AppContext(
        host: .shell, events: EventTap(),
        settings: SettingsStore(directory: FileManager.default.temporaryDirectory)
    )

    init() { log = [] }

    @Test func waitsForPermissionThenStopsInReverse() {
        var granted = false
        let host = FeatureHost(features: [PlainFeature.self, GuardedFeature.self], context: context) { _ in granted }
        host.startReady()
        #expect(log == ["plain start"])
        #expect(host.missingPermissions == [.accessibility])
        granted = true
        host.startReady()
        host.startReady()
        #expect(host.missingPermissions.isEmpty)
        host.stopAll()
        #expect(log == ["plain start", "guarded start", "guarded stop", "plain stop"])
    }

    @Test func aFailedFeatureIsCleanedUpAndDoesNotBlockOthers() {
        let host = FeatureHost(features: [BrokenFeature.self, PlainFeature.self], context: context) { _ in true }
        host.startReady()
        #expect(log == ["broken stop", "plain start"])
        #expect(host.failures.count == 1)
    }

    @Test func ignoresFeaturesOfTheOtherApp() {
        _ = FeatureHost(features: [OtherAppFeature.self], context: context) { _ in true }
        #expect(log.isEmpty)
    }
}
