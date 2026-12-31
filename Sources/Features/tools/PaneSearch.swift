import DeskCore
import DeskSystem
import Foundation

/// A pane's search: the folder's own items narrow at once, and matches from the folders below follow.
@MainActor
final class PaneSearch {
    /// A pause in typing, so each letter does not start a new search.
    private static let pause = Duration.milliseconds(250)

    private(set) var text = ""
    private(set) var isRunning = false
    private var filter: NameFilter?
    private var found: [FolderItem] = []
    private var work: Task<Void, Never>?
    /// Called when more matches arrive, and when the search ends.
    private let changed: () -> Void

    init(changed: @escaping () -> Void) {
        self.changed = changed
    }

    var isActive: Bool { filter != nil }

    /// - Parameter folder: where to look below, or nil to only narrow the listing.
    func start(_ text: String, below folder: URL?, showsHidden: Bool) {
        work?.cancel()
        self.text = text
        filter = NameFilter(text)
        found = []
        isRunning = filter != nil && folder != nil
        guard let filter, let folder else { return }
        work = Task { [weak self] in
            try? await Task.sleep(for: Self.pause)
            guard !Task.isCancelled else { return }
            for await batch in FolderSearch.matches(filter, below: folder, showsHidden: showsHidden) {
                guard !Task.isCancelled, let self else { return }
                found += batch
                changed()
            }
            guard !Task.isCancelled, let self else { return }
            isRunning = false
            changed()
        }
    }

    func stop() { start("", below: nil, showsHidden: false) }

    /// What to show, given the folder's own items.
    func results(from own: [FolderItem]) -> [FolderItem] {
        guard let filter else { return own }
        return own.filter { filter.matches($0.name) } + found
    }

    /// Drops matches that have been moved or deleted since.
    func removeMissing() { found.removeAll { !FileManager.default.fileExists(atPath: $0.url.path) } }
}
