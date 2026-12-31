/// Empty places before a button.
public struct TaskbarGap: Equatable, Codable, Sendable {
    public let item: TaskbarItemID
    public let places: Int

    public init(item: TaskbarItemID, places: Int) {
        self.item = item
        self.places = places
    }
}
