import AppKit

/// Starts features as their permissions arrive and stops them in reverse order.
@MainActor
public final class FeatureHost {
    public struct Failure {
        public let feature: String
        public let error: any Error
    }

    private struct Entry {
        let name: String
        let permissions: [Permission]
        let feature: any Feature
    }

    private var waiting: [Entry]
    private var running: [Entry] = []
    public private(set) var failures: [Failure] = []
    private let isGranted: (Permission) -> Bool

    public init(
        features: [any Feature.Type],
        context: AppContext,
        isGranted: @escaping (Permission) -> Bool = { $0.isGranted }
    ) {
        self.isGranted = isGranted
        waiting = features.filter { $0.host == context.host }.map {
            Entry(name: String(describing: $0), permissions: $0.requiredPermissions, feature: $0.init(context: context))
        }
    }

    public var missingPermissions: [Permission] {
        Permission.allCases.filter { permission in
            waiting.contains { $0.permissions.contains(permission) } && !isGranted(permission)
        }
    }

    /// The items of all running features, with a line between the groups.
    public var menuItems: [NSMenuItem] {
        let groups = MenuGroup.allCases.map { group in
            running.flatMap { $0.feature.menuItems(in: group) }
        }
        return NSMenuItem.separated(groups)
    }

    /// Safe to call repeatedly. A feature that fails to start is recorded and not retried.
    public func startReady() {
        let ready = waiting.filter { $0.permissions.allSatisfy(isGranted) }
        waiting.removeAll { entry in ready.contains { $0.feature === entry.feature } }
        for entry in ready {
            do {
                try entry.feature.start()
                running.append(entry)
            } catch {
                entry.feature.stop()
                failures.append(Failure(feature: entry.name, error: error))
            }
        }
    }

    public func stopAll() {
        for entry in running.reversed() { entry.feature.stop() }
        running.removeAll()
    }
}

extension NSMenuItem {
    /// The groups that have items, with a line between them. Every line is its own item, because a menu refuses one twice.
    public static func separated(_ groups: [[NSMenuItem]]) -> [NSMenuItem] {
        groups.filter { !$0.isEmpty }.enumerated().flatMap { index, group in index == 0 ? group : [.separator()] + group }
    }
}
