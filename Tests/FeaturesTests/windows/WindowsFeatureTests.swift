import DeskCore
import DeskRuntime
import Foundation
import Testing
@testable import DeskFeatures

struct CloseWatchTests {
    @Test func aClosedWindowIsReportedAtOnce() {
        var watch = CloseWatch(clickedAt: 10)
        #expect(watch.update(windowExists: false, isPrompting: false, at: 10.2) == .closed)
    }

    @Test func aSavePromptIsWaitedForThenCancelled() {
        var watch = CloseWatch(clickedAt: 10)
        #expect(watch.update(windowExists: true, isPrompting: true, at: 60) == .waiting)
        #expect(watch.update(windowExists: true, isPrompting: false, at: 61) == .waiting)
        #expect(watch.update(windowExists: true, isPrompting: false, at: 63) == .cancelled)
    }

    @Test func aWindowClosedFromThePromptCountsAsClosed() {
        var watch = CloseWatch(clickedAt: 10)
        _ = watch.update(windowExists: true, isPrompting: true, at: 60)
        #expect(watch.update(windowExists: false, isPrompting: false, at: 60.3) == .closed)
    }
}

@MainActor
struct QuitExceptionsTests {
    @Test func changesApplyAtOnceAndSurviveARestart() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "exceptions-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let exceptions = try QuitExceptions(settings: SettingsStore(directory: directory))
        try exceptions.setKeepsRunning(true, for: "chat.app")
        #expect(exceptions.rule.keepsRunning("chat.app"))
        let reloaded = try QuitExceptions(settings: SettingsStore(directory: directory))
        #expect(reloaded.rule.keepsRunning("chat.app"))
        try reloaded.setKeepsRunning(false, for: "chat.app")
        #expect(try !QuitExceptions(settings: SettingsStore(directory: directory)).rule.keepsRunning("chat.app"))
    }
}
