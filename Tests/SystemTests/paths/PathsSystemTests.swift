import CoreGraphics
import DeskCore
import Testing
@testable import DeskSystem

struct TouchFrameTests {
    private func read(_ fingers: [(id: Int32, state: Int32, x: Float, y: Float)]) -> [Touch] {
        let size = TouchFrame.recordSize
        let records = UnsafeMutableRawPointer.allocate(byteCount: size * fingers.count, alignment: 8)
        defer { records.deallocate() }
        for (index, finger) in fingers.enumerated() {
            let record = records + index * size
            record.storeBytes(of: finger.id, toByteOffset: 16, as: Int32.self)
            record.storeBytes(of: finger.state, toByteOffset: 20, as: Int32.self)
            record.storeBytes(of: finger.x, toByteOffset: 32, as: Float.self)
            record.storeBytes(of: finger.y, toByteOffset: 36, as: Float.self)
        }
        return TouchFrame.touches(records, count: fingers.count)
    }

    @Test func readsEachFinger() {
        #expect(read([(1, 4, 0.25, 0.5), (2, 3, 0.75, 1)]) == [Touch(id: 1, x: 0.25, y: 0.5), Touch(id: 2, x: 0.75, y: 1)])
    }

    @Test func leavesOutFingersThatOnlyHover() {
        #expect(read([(1, 2, 0, 0), (2, 4, 0.5, 0.5), (3, 7, 0, 0)]).map(\.id) == [2])
    }

    @Test func anEmptyFrameHasNoFingers() {
        #expect(TouchFrame.touches(nil, count: 0).isEmpty)
    }
}

@MainActor
struct TrackpadTapsTests {
    @Test func startsAgainAfterStopping() throws {
        let taps = TrackpadTaps {}
        for _ in 0..<2 {
            try taps.start()
            taps.stop()
        }
    }
}

@MainActor
struct FileDialogTests {
    @Test func thePathBoxOpensWithShiftCommandG() {
        let keys = FileDialog.pathBoxKeys()
        #expect(keys.map(\.type) == [.keyDown, .keyUp])
        #expect(keys.allSatisfy { $0.getIntegerValueField(.keyboardEventKeycode) == 5 && $0.flags.contains([.maskCommand, .maskShift]) })
    }
}
