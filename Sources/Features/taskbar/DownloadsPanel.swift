import AppKit
import DeskCore
import DeskSystem
import SwiftUI

@MainActor
@Observable
final class DownloadsModel {
    struct Row: Identifiable {
        let file: Download
        let age: String
        var icon: NSImage

        var id: URL { file.id }
    }

    private(set) var rows: [Row] = []
    /// Set when there are no rows to list.
    private(set) var message: String?

    func fill(_ result: Result<[Download], any Error>, now: Date = .now) {
        switch result {
        case .success(let files):
            rows = files.map { Row(file: $0, age: Downloads.age(of: $0.added, now: now), icon: NSWorkspace.shared.icon(forFile: $0.url.path)) }
            message = files.isEmpty ? "No downloads yet" : nil
        case .failure:
            rows = []
            message = "Downloads cannot be read. Allow Better Mac in System Settings, under Privacy & Security, Files and Folders."
        }
    }

    func show(_ picture: NSImage, for id: URL) {
        guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
        rows[index].icon = picture
    }
}

/// The window of the list. It takes the keyboard for Escape without bringing this app to the front.
final class DownloadsPanel: NSPanel {
    var dismiss: () -> Void = {}

    init(content: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        level = NSWindow.Level(rawValue: TaskbarPanel.stackLevel.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        contentView = content
    }

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { dismiss() }

    override func resignKey() {
        super.resignKey()
        // A file being dragged out still needs the list.
        if NSEvent.pressedMouseButtons == 0 { dismiss() }
    }
}

struct DownloadsView: View {
    static let width: CGFloat = 320

    let model: DownloadsModel
    let open: (Download) -> Void
    let menu: (Download) -> NSMenu
    let dragged: () -> Void
    let openFolder: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Downloads").font(.system(size: 13, weight: .semibold)).padding(.horizontal, 8).padding(.vertical, 4)
            ForEach(model.rows) { row in
                DownloadRow(row: row, open: { open(row.file) }, menu: { menu(row.file) }, dragged: dragged)
            }
            if let message = model.message {
                Text(message).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(8)
            }
            Divider().padding(.vertical, 2)
            FooterRow(title: "Open Downloads", action: openFolder)
        }
        .padding(8)
        .frame(width: Self.width)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .fixedSize()
    }
}

private struct DownloadRow: View {
    let row: DownloadsModel.Row
    let open: () -> Void
    let menu: () -> NSMenu
    let dragged: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: row.icon).resizable().scaledToFit().frame(width: 28, height: 28)
            Text(row.file.name).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(row.age).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize()
        }
        .padding(.horizontal, 8)
        .frame(height: 38)
        .background(ButtonHighlight(level: isHovered ? .strong : .none))
        .onHoverAlways { isHovered = $0 }
        .overlay {
            ClickCatcher(click: open, menuPlace: .pointer, menu: menu, file: row.file.url, fileDragged: dragged)
        }
        .accessibilityElement()
        .accessibilityLabel("\(row.file.name), \(row.age)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
    }
}

private struct FooterRow: View {
    let title: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Text(title)
            .font(.system(size: 13))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .frame(height: 30)
            .background(ButtonHighlight(level: isHovered ? .strong : .none))
            .onHoverAlways { isHovered = $0 }
            .overlay { ClickCatcher(click: action) }
            .accessibilityElement()
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }
}
