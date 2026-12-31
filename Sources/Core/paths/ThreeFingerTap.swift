/// One finger on the trackpad. Positions run from 0 to 1 across the pad.
public struct Touch: Equatable, Sendable {
    public let id: Int
    public let x: Double
    public let y: Double

    public init(id: Int, x: Double, y: Double) {
        self.id = id
        self.x = x
        self.y = y
    }
}

/// Tells a three-finger tap from a three-finger drag, a rest and every other touch.
public struct ThreeFingerTap: Sendable {
    /// From the first finger down to the last finger up, in seconds.
    static let longest = 0.4
    /// Far enough for a finger that rolls while tapping, and too short for a drag.
    static let furthest = 0.03
    private static let fingers = 3

    private var began: Double?
    private var starts: [Int: Touch] = [:]
    private var mostAtOnce = 0
    private var hasMoved = false

    public init() {}

    /// - Parameter touches: the fingers down now, empty when the last one lifts.
    /// - Returns: true on the frame that completes a tap.
    public mutating func add(_ touches: [Touch], at time: Double) -> Bool {
        guard !touches.isEmpty else {
            defer { self = ThreeFingerTap() }
            guard let began else { return false }
            return mostAtOnce == Self.fingers && starts.count == Self.fingers && !hasMoved && time - began <= Self.longest
        }
        if began == nil { began = time }
        mostAtOnce = max(mostAtOnce, touches.count)
        for touch in touches {
            let start = starts[touch.id, default: touch]
            starts[touch.id] = start
            let x = touch.x - start.x, y = touch.y - start.y
            if x * x + y * y > Self.furthest * Self.furthest { hasMoved = true }
        }
        return false
    }
}
