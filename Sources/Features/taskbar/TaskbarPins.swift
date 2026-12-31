import DeskCore
import DeskRuntime
import Foundation

/// The saved taskbar pins. Explorer changes them too, from its own process.
@MainActor
final class TaskbarPins {
    private static let key = "taskbar-pins"
    private static let changed = Notification.Name("com.macdesktop.taskbar-pins")

    private let settings: SettingsStore
    private var observer: (any NSObjectProtocol)?

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func load() throws -> [TaskbarItemID] { try settings.load([TaskbarItemID].self, for: Self.key) ?? [] }

    func setPinned(_ isPinned: Bool, _ id: TaskbarItemID) throws {
        var list = TaskbarList(pins: try load())
        if isPinned { list.pin(id) } else { list.unpin(id) }
        try save(list.pins)
    }

    /// Pins apps before all others, in this order. Apps that are already pinned keep their places.
    func pinFirst(_ ids: [TaskbarItemID]) throws {
        let saved = try load()
        try save(ids.filter { !saved.contains($0) } + saved)
    }

    func save(_ pins: [TaskbarItemID]) throws {
        try settings.save(pins, for: Self.key)
        DistributedNotificationCenter.default().postNotificationName(Self.changed, object: nil, userInfo: nil, deliverImmediately: true)
    }

    /// Reports changes from any process, this one included.
    func observe(_ change: @escaping @MainActor () -> Void) {
        stopObserving()
        observer = DistributedNotificationCenter.default().addObserver(forName: Self.changed, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated(change)
        }
    }

    func stopObserving() {
        observer.map(DistributedNotificationCenter.default().removeObserver)
        observer = nil
    }
}
