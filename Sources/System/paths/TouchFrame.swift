import DeskCore

/// Reads the touch records that the private MultitouchSupport framework hands out. Their layout is not documented.
enum TouchFrame {
    static let recordSize = 96
    private static let identifier = 16, state = 20, x = 32, y = 36
    /// Landing and touching. The other states are a finger near the surface.
    private static let down: ClosedRange<Int32> = 3...4

    static func touches(_ records: UnsafeRawPointer?, count: Int) -> [Touch] {
        guard let records, count > 0 else { return [] }
        return (0..<count).compactMap { index in
            let record = records + index * recordSize
            guard down.contains(record.load(fromByteOffset: state, as: Int32.self)) else { return nil }
            return Touch(
                id: Int(record.load(fromByteOffset: identifier, as: Int32.self)),
                x: Double(record.load(fromByteOffset: x, as: Float.self)), y: Double(record.load(fromByteOffset: y, as: Float.self))
            )
        }
    }
}
