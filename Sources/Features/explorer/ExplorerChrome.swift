import AppKit
import DeskCore
import SwiftUI

/// Everything above the files: tabs, navigation with the address bar, and the command bar.
struct ExplorerChrome: View {
    let model: ChromeModel
    let actions: ChromeActions

    var body: some View {
        VStack(spacing: 0) {
            TabStrip(model: model, actions: actions)
            HStack(spacing: 4) {
                ChromeButton(symbol: "arrow.left", title: "Back", isEnabled: model.canGoBack, action: actions.back)
                ChromeButton(symbol: "arrow.right", title: "Forward", isEnabled: model.canGoForward, action: actions.forward)
                ChromeButton(symbol: "arrow.up", title: "Up", isEnabled: model.canGoUp, action: actions.up)
                ChromeButton(symbol: "arrow.clockwise", title: "Refresh", action: actions.refresh)
                AddressBar(model: model, actions: actions).padding(.leading, 6)
                SearchBox(model: model, actions: actions).padding(.leading, 6)
            }
            .padding(.horizontal, 10)
            .frame(height: 48)
            Color(ExplorerTheme.line).frame(height: 1)
            CommandBar(model: model, actions: actions)
            Color(ExplorerTheme.line).frame(height: 1)
        }
        .background(Color(ExplorerTheme.bar))
    }
}

/// A flat button that lights up under the pointer.
struct ChromeButton: View {
    let symbol: String
    let title: String
    var isEnabled = true
    var side: CGFloat = 32
    var isOn = false
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13)).frame(width: side, height: side)
                .background(RoundedRectangle(cornerRadius: 4).fill(.primary.opacity(isOn ? 0.12 : (isHovered && isEnabled ? 0.07 : 0))))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct TabStrip: View {
    let model: ChromeModel
    let actions: ChromeActions
    /// Room for the window's red, yellow and green buttons.
    private static let leading: CGFloat = 84

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(model.tabs) { tab in
                TabItem(tab: tab, isSelected: tab.id == model.selectedTab, actions: actions)
            }
            ChromeButton(symbol: "plus", title: "New tab", side: 28, action: actions.newTab).padding(.horizontal, 6).padding(.bottom, 3)
            Color.clear.contentShape(Rectangle()).gesture(WindowDragGesture())
        }
        .padding(.leading, Self.leading)
        .frame(height: 40)
        .background(Color(ExplorerTheme.strip))
    }
}

private struct TabItem: View {
    let tab: ChromeModel.Tab
    let isSelected: Bool
    let actions: ChromeActions
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: ExplorerIcons.icon(for: tab.location, side: 16))
            Text(tab.title).font(.system(size: ExplorerText.points(12))).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
            ChromeButton(symbol: "xmark", title: "Close tab", side: 22) { actions.closeTab(tab.id) }
                .opacity(isSelected || isHovered ? 1 : 0)
        }
        .padding(.leading, 12).padding(.trailing, 6)
        .frame(minWidth: 90, idealWidth: 230, maxWidth: 230)
        .frame(height: 33)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 8, topTrailingRadius: 8)
                .fill(isSelected ? Color(ExplorerTheme.bar) : .primary.opacity(isHovered ? 0.06 : 0))
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture { actions.selectTab(tab.id) }
        .overlay { MiddleClick { actions.closeTab(tab.id) } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(tab.title) tab")
    }
}

/// Listens for the middle mouse button and lets every other click through.
private struct MiddleClick: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.action = action }

    final class Catcher: NSView {
        var action: () -> Void = {}

        override func hitTest(_ point: NSPoint) -> NSView? {
            let type = NSApp.currentEvent?.type
            return type == .otherMouseDown || type == .otherMouseUp ? super.hitTest(point) : nil
        }

        override func otherMouseUp(with event: NSEvent) {
            if event.buttonNumber == 2 { action() }
        }
    }
}

/// The path as clickable folders. A click on the empty part turns it into text.
private struct AddressBar: View {
    let model: ChromeModel
    let actions: ChromeActions

    var body: some View {
        HStack(spacing: 2) {
            Image(nsImage: ExplorerIcons.icon(for: model.location, side: 16)).padding(.leading, 10).padding(.trailing, 4)
            if model.isEditingPath {
                AddressField(
                    text: model.location.folder?.path ?? model.crumbs.last?.name ?? "",
                    submit: {
                        model.isEditingPath = false
                        actions.goToText($0)
                    },
                    cancel: {
                        model.isEditingPath = false
                        actions.returnToFiles()
                    }
                )
            } else {
                // Drops folders from the left until the rest fits.
                ViewThatFits(in: .horizontal) {
                    ForEach(Array(model.crumbs.indices), id: \.self) { first in
                        CrumbRow(crumbs: Array(model.crumbs[first...]), hidden: Array(model.crumbs[..<first]), actions: actions)
                    }
                }
                .layoutPriority(1)
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { model.isEditingPath = true }
                    .accessibilityElement()
                    .accessibilityLabel("Type a path")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { model.isEditingPath = true }
            }
        }
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(ExplorerTheme.field)))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(ExplorerTheme.line)))
        .overlay(alignment: .bottom) {
            if model.isEditingPath { Color(ExplorerTheme.accent).frame(height: 2).clipShape(Capsule()).padding(.horizontal, 2) }
        }
    }
}

private struct CrumbRow: View {
    let crumbs: [ChromeModel.Crumb]
    let hidden: [ChromeModel.Crumb]
    let actions: ChromeActions

    var body: some View {
        HStack(spacing: 0) {
            if !hidden.isEmpty {
                Menu {
                    ForEach(hidden.reversed()) { crumb in Button(crumb.name) { actions.go(crumb.location) } }
                } label: {
                    Text("…").font(.system(size: ExplorerText.points(13)))
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(.horizontal, 6)
                .accessibilityLabel("Earlier folders")
            }
            ForEach(crumbs) { crumb in
                CrumbPart(label: crumb.name) { actions.go(crumb.location) } content: {
                    Text(crumb.name).font(.system(size: ExplorerText.points(13))).lineLimit(1).fixedSize().padding(.horizontal, 6)
                }
                CrumbPart(label: "Folders in \(crumb.name)") { actions.showChildren(crumb.location) } content: {
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).frame(width: 18)
                }
            }
        }
    }
}

private struct CrumbPart<Content: View>: View {
    let label: String
    let action: () -> Void
    @ViewBuilder let content: Content
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            content.frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 4).fill(.primary.opacity(isHovered ? 0.07 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(label)
    }
}

private struct CommandBar: View {
    let model: ChromeModel
    let actions: ChromeActions

    var body: some View {
        HStack(spacing: 4) {
            CommandMenu(title: "New", symbol: "plus.circle") {
                ForEach([FileCommand.newFolder, .newTextDocument], id: \.self) { command in
                    Button(command.title, systemImage: command.symbol) { actions.perform(command) }
                }
            }
            .disabled(!model.commands.contains(.newFolder))
            divider
            ForEach([FileCommand.cut, .copy, .paste, .rename, .delete], id: \.self) { command in
                ChromeButton(symbol: command.symbol, title: command.title, isEnabled: model.commands.contains(command)) {
                    actions.perform(command)
                }
            }
            ChromeButton(symbol: "arrow.uturn.backward", title: model.undoTitle ?? "Undo", isEnabled: model.undoTitle != nil, action: actions.undo)
            divider
            CommandMenu(title: "Sort", symbol: "arrow.up.arrow.down") {
                Picker("Sort by", selection: sortKey) {
                    Text("Name").tag(FolderSort.Key.name)
                    Text("Date modified").tag(FolderSort.Key.modified)
                    Text("Type").tag(FolderSort.Key.kind)
                    Text("Size").tag(FolderSort.Key.size)
                }
                .pickerStyle(.inline).labelsHidden()
                Picker("Order", selection: sortsAscending) {
                    Text("Ascending").tag(true)
                    Text("Descending").tag(false)
                }
                .pickerStyle(.inline).labelsHidden()
            }
            .disabled(model.location.isPage)
            CommandMenu(title: "View", symbol: "square.grid.2x2") {
                Picker("Layout", selection: mode) {
                    Text("Large icons").tag(FolderViewMode.icons)
                    Text("Details").tag(FolderViewMode.list)
                }
                .pickerStyle(.inline).labelsHidden().disabled(model.location.isPage)
                Button("Apply to all folders…", action: actions.applyToAllFolders).disabled(model.location.isPage)
                Divider()
                Picker("Text size", selection: textSize) {
                    ForEach(ExplorerTextSize.allCases, id: \.self) { size in Text(size.title).tag(size) }
                }
                Divider()
                Toggle("Split view", isOn: Binding(get: { model.isSplit }, set: { _ in actions.toggleSplit() }))
                Toggle("Preview pane", isOn: Binding(get: { model.showsPreview }, set: { _ in actions.togglePreview() }))
                Toggle("Hidden items", isOn: Binding(
                    get: { model.options.showsHidden }, set: { shows in actions.change { $0.showsHidden = shows } }
                ))
            }
            if model.canExtract {
                divider
                Button(action: actions.extract) {
                    Label("Extract all", systemImage: "archivebox").font(.system(size: ExplorerText.points(12.5))).padding(.horizontal, 10).frame(height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            ChromeButton(symbol: "sidebar.right", title: "Preview pane", isOn: model.showsPreview, action: actions.togglePreview)
        }
        .padding(.horizontal, 10)
        .frame(height: 44)
    }

    private var divider: some View { Color(ExplorerTheme.line).frame(width: 1, height: 20).padding(.horizontal, 4) }

    private var sortKey: Binding<FolderSort.Key> {
        Binding(get: { model.options.sort.key }, set: { key in
            actions.change { if $0.sort.key != key { $0.sort.choose(key) } }
        })
    }

    private var sortsAscending: Binding<Bool> {
        Binding(get: { model.options.sort.isAscending }, set: { up in actions.change { $0.sort.isAscending = up } })
    }

    private var textSize: Binding<ExplorerTextSize> {
        Binding(get: { ExplorerText.shared.size }, set: actions.setTextSize)
    }

    private var mode: Binding<FolderViewMode> {
        Binding(get: { model.options.mode }, set: { mode in actions.change { $0.mode = mode } })
    }
}

private struct CommandMenu<Items: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let items: Items
    @State private var isHovered = false

    var body: some View {
        Menu { items } label: {
            Label {
                Text(title)
            } icon: {
                // A menu button is announced by its picture, so the picture carries the title.
                Image(nsImage: NSImage(systemSymbolName: symbol, accessibilityDescription: title) ?? NSImage())
            }
            .labelStyle(.titleAndIcon).font(.system(size: ExplorerText.points(12.5)))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 4).fill(.primary.opacity(isHovered ? 0.07 : 0)))
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
    }
}

/// The bottom bar: counts on the left, the Details and Large icons switch on the right.
struct ExplorerStatusBar: View {
    let model: ChromeModel
    let actions: ChromeActions

    var body: some View {
        HStack(spacing: 14) {
            Text(model.status.count)
            if !model.status.selection.isEmpty {
                Color(ExplorerTheme.line).frame(width: 1, height: 12)
                Text(model.status.selection)
            }
            Spacer()
            HStack(spacing: 2) {
                ChromeButton(symbol: "list.bullet", title: "Details", isEnabled: !model.location.isPage, side: 22, isOn: model.options.mode == .list) {
                    actions.change { $0.mode = .list }
                }
                ChromeButton(symbol: "square.grid.2x2", title: "Large icons", isEnabled: !model.location.isPage, side: 22, isOn: model.options.mode == .icons) {
                    actions.change { $0.mode = .icons }
                }
            }
        }
        .font(.system(size: ExplorerText.points(11.5)))
        .padding(.leading, 14).padding(.trailing, 8)
        .frame(height: 26)
        .background(Color(ExplorerTheme.bar))
    }
}
