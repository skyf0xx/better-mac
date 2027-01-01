import DeskCore
import Foundation

/// What the bars around the files show. Always describes the active pane of the active tab.
@MainActor
@Observable
final class ChromeModel {
    struct Tab: Identifiable, Equatable {
        let id: UUID
        var title: String
        var location: ExplorerLocation
    }

    struct Crumb: Identifiable, Equatable {
        let location: ExplorerLocation
        let name: String
        var id: ExplorerLocation { location }
    }

    var tabs: [Tab] = []
    var selectedTab: UUID?
    var canGoBack = false
    var canGoForward = false
    var canGoUp = false
    var crumbs: [Crumb] = []
    var options = FolderViewOptions()
    var isSplit = false
    var showsPreview = false
    var commands: Set<FileCommand> = []
    var undoTitle: String?
    var canExtract = false
    var searchText = ""
    var searchPrompt = ""
    var status = PaneStatus()
    var isEditingPath = false

    var location: ExplorerLocation { crumbs.last?.location ?? .home }
}

/// The two halves of the status bar's text.
struct PaneStatus: Equatable {
    var count = ""
    var selection = ""

    init() {}

    init(total: Int, selected: [FolderItem]) {
        count = total == 1 ? "1 item" : "\(total.formatted()) items"
        guard !selected.isEmpty else { return }
        selection = selected.count == 1 ? "1 item selected" : "\(selected.count.formatted()) items selected"
        let sizes = selected.compactMap(\.size)
        if sizes.count == selected.count { selection += "  \(FileDetails.shortSize(sizes.reduce(0, +)))" }
    }
}

@MainActor
struct ChromeActions {
    var selectTab: (UUID) -> Void
    var closeTab: (UUID) -> Void
    var newTab: () -> Void
    var back: () -> Void
    var forward: () -> Void
    var up: () -> Void
    var refresh: () -> Void
    var go: (ExplorerLocation) -> Void
    var goToText: (String) -> Void
    /// Gives the keyboard back after the address bar is left.
    var returnToFiles: () -> Void
    /// Opens a menu of the folders inside a location.
    var showChildren: (ExplorerLocation) -> Void
    var change: ((inout FolderViewOptions) -> Void) -> Void
    /// Gives every folder the view of the one shown.
    var applyToAllFolders: () -> Void
    var toggleSplit: () -> Void
    var togglePreview: () -> Void
    var setTextSize: (ExplorerTextSize) -> Void
    var perform: (FileCommand) -> Void
    var undo: () -> Void
    var extract: () -> Void
    var search: (String) -> Void
    /// Return in the search box.
    var finishSearch: () -> Void
}
