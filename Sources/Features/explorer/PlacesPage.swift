import AppKit
import DeskCore
import DeskSystem
import SwiftUI

/// The contents of Home and This Mac.
@MainActor
@Observable
final class PlacesModel {
    struct Tile: Identifiable {
        let location: ExplorerLocation
        let name: String
        let detail: String
        var usedShare: Double?
        var canEject = false
        var id: ExplorerLocation { location }
    }

    struct File: Identifiable {
        let url: URL
        let used: Date
        var id: URL { url }
    }

    var folders: [Tile] = []
    var files: [File] = []
    var drives: [Tile] = []
    var isHome = true
    /// The chosen tile or file.
    var chosen: URL?
}

struct PlacesPage: View {
    struct Actions {
        var go: (ExplorerLocation) -> Void
        var open: (URL) -> Void
        var openInNewTab: (ExplorerLocation) -> Void
        var unpin: (URL) -> Void
        var eject: (URL) -> Void
        var focused: () -> Void
    }

    let model: PlacesModel
    let actions: Actions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if model.isHome {
                    PageHeading("Quick access")
                    grid(model.folders, minimum: 230) { tile in
                        PlaceTile(tile: tile, isChosen: isChosen(tile))
                    }
                    PageHeading("Recent").padding(.top, 14)
                    if model.files.isEmpty {
                        // macOS keeps these files from an app until the user has let it into their folders.
                        Text("Files you open show up here once Explorer has access to your Desktop, Documents and Downloads. macOS asks when you first open them.")
                            .font(.system(size: ExplorerText.points(12))).foregroundStyle(.secondary).padding(.horizontal, 10)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(model.files) { file in
                                RecentRow(file: file, isChosen: model.chosen == file.url)
                                    .gesture(TapGesture(count: 2).onEnded { actions.open(file.url) })
                                    .simultaneousGesture(TapGesture().onEnded { choose(file.url) })
                            }
                        }
                    }
                } else {
                    PageHeading("Devices and drives")
                    grid(model.drives, minimum: 270) { tile in DriveTile(tile: tile, isChosen: isChosen(tile)) }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(ExplorerTheme.content).onTapGesture { choose(nil) })
    }

    private func grid(_ tiles: [PlacesModel.Tile], minimum: CGFloat, @ViewBuilder tile: @escaping (PlacesModel.Tile) -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum, maximum: minimum + 60), spacing: 6)], alignment: .leading, spacing: 6) {
            ForEach(tiles) { item in
                tile(item)
                    .gesture(TapGesture(count: 2).onEnded { actions.go(item.location) })
                    .simultaneousGesture(TapGesture().onEnded { choose(item.location.folder) })
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { actions.go(item.location) }
                    .contextMenu {
                        Button("Open") { actions.go(item.location) }
                        Button("Open in new tab") { actions.openInNewTab(item.location) }
                        if model.isHome, let folder = item.location.folder {
                            Divider()
                            Button("Unpin from Quick access") { actions.unpin(folder) }
                        }
                        if item.canEject, let drive = item.location.folder {
                            Divider()
                            Button("Eject") { actions.eject(drive) }
                        }
                    }
            }
        }
    }

    private func isChosen(_ tile: PlacesModel.Tile) -> Bool { tile.location.folder != nil && model.chosen == tile.location.folder }

    private func choose(_ url: URL?) {
        model.chosen = url
        actions.focused()
    }
}

private struct PageHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: ExplorerText.points(13), weight: .semibold)) }
}

private struct SoftBackground: ViewModifier {
    let isChosen: Bool
    @State private var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 4).fill(isChosen ? Color(ExplorerTheme.selection) : (isHovered ? Color(ExplorerTheme.hover) : .clear)))
            .contentShape(Rectangle())
            .onHover { isHovered = $0 }
    }
}

private struct PlaceTile: View {
    let tile: PlacesModel.Tile
    let isChosen: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: ExplorerIcons.icon(for: tile.location, side: 40))
            VStack(alignment: .leading, spacing: 2) {
                Text(tile.name).font(.system(size: ExplorerText.points(13))).lineLimit(1)
                Text(tile.detail).font(.system(size: ExplorerText.points(11))).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            Image(systemName: "pin").font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .padding(10)
        .modifier(SoftBackground(isChosen: isChosen))
    }
}

private struct DriveTile: View {
    let tile: PlacesModel.Tile
    let isChosen: Bool
    /// Windows turns the bar red when a drive is nearly full.
    private static let nearlyFull = 0.9

    var body: some View {
        HStack(spacing: 12) {
            Image(nsImage: ExplorerIcons.drive(side: 44))
            VStack(alignment: .leading, spacing: 4) {
                Text(tile.name).font(.system(size: ExplorerText.points(13))).lineLimit(1)
                if let used = tile.usedShare {
                    GeometryReader { space in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(.primary.opacity(0.12))
                            Rectangle().fill(used > Self.nearlyFull ? .red : Color(ExplorerTheme.accent)).frame(width: space.size.width * used)
                        }
                    }
                    .frame(height: 12)
                }
                Text(tile.detail).font(.system(size: ExplorerText.points(11))).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .modifier(SoftBackground(isChosen: isChosen))
    }
}

private struct RecentRow: View {
    let file: PlacesModel.File
    let isChosen: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: ExplorerIcons.file(file.url, side: ExplorerText.icon(20)))
            Text(file.url.lastPathComponent).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
            Text(ExplorerFormat.date(file.used)).foregroundStyle(.secondary).frame(width: ExplorerText.points(140) + 20, alignment: .leading)
            Text(file.url.deletingLastPathComponent().lastPathComponent).foregroundStyle(.secondary).lineLimit(1)
                .frame(width: 170, alignment: .leading)
        }
        .font(.system(size: ExplorerText.points(13)))
        .padding(.horizontal, 10)
        .frame(height: ExplorerText.row(30))
        .modifier(SoftBackground(isChosen: isChosen))
    }
}
