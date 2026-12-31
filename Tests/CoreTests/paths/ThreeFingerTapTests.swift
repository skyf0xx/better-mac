import Testing
@testable import DeskCore

struct ThreeFingerTapTests {
    private func fingers(_ count: Int, movedBy distance: Double = 0) -> [Touch] {
        (0..<count).map { Touch(id: $0, x: 0.3 + Double($0) * 0.1 + distance, y: 0.5) }
    }

    /// Feeds frames and returns how many taps they made.
    private func taps(_ frames: [(touches: [Touch], time: Double)]) -> Int {
        var tap = ThreeFingerTap()
        return frames.count { tap.add($0.touches, at: $0.time) }
    }

    @Test func threeFingersDownAndUpIsATap() {
        #expect(taps([(fingers(3), 10), (fingers(3), 10.1), ([], 10.15)]) == 1)
    }

    @Test func fingersMayLandAndLiftOneByOne() {
        #expect(taps([(fingers(1), 0), (fingers(2), 0.02), (fingers(3), 0.04), (fingers(2), 0.12), (fingers(1), 0.14), ([], 0.16)]) == 1)
    }

    @Test func aSmallRollIsStillATap() {
        #expect(taps([(fingers(3), 0), (fingers(3, movedBy: 0.01), 0.1), ([], 0.15)]) == 1)
    }

    @Test func aDragIsNotATapEvenWhenItReturns() {
        #expect(taps([(fingers(3), 0), (fingers(3, movedBy: 0.1), 0.1), (fingers(3), 0.2), ([], 0.25)]) == 0)
    }

    @Test func restingFingersAreNotATap() {
        #expect(taps([(fingers(3), 0), (fingers(3), 0.6), ([], 0.7)]) == 0)
    }

    @Test(arguments: [1, 2, 4, 5]) func otherFingerCountsAreIgnored(count: Int) {
        #expect(taps([(fingers(count), 0), ([], 0.1)]) == 0)
    }

    @Test func threeSeparateTouchesAreNotATap() {
        let frames = (0..<3).map { ([Touch(id: $0, x: 0.5, y: 0.5)], Double($0) * 0.05) }
        #expect(taps(frames + [([], 0.2)]) == 0)
    }

    @Test func eachTapCountsOnce() {
        #expect(taps([(fingers(3), 0), ([], 0.1), ([], 0.11), (fingers(3), 0.5), ([], 0.6)]) == 2)
    }

    @Test func aDragDoesNotSpoilTheNextTap() {
        #expect(taps([(fingers(3), 0), (fingers(3, movedBy: 0.3), 0.1), ([], 0.2), (fingers(3), 1), ([], 1.1)]) == 1)
    }
}
