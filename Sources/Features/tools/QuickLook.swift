import AppKit
import DeskCore
import QuickLookUI

/// Previews the selected files with Space, using the Mac's own Quick Look window.
extension PaneController: @preconcurrency QLPreviewPanelDataSource, @preconcurrency QLPreviewPanelDelegate {
    private var previewable: [URL] { location.archive == nil ? selectedItems.map(\.url) : [] }

    var canPreview: Bool { !previewable.isEmpty }

    func togglePreview() {
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible { panel.orderOut(nil) } else if canPreview { panel.makeKeyAndOrderFront(nil) }
    }

    /// Follows the selection while the window is open.
    func updatePreview() {
        guard QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared(), panel.isVisible, panel.dataSource === self else { return }
        panel.reloadData()
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        attach(panel, isMine: true)
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        attach(panel, isMine: false)
    }

    /// macOS calls these on the main thread without saying so.
    private nonisolated func attach(_ panel: QLPreviewPanel, isMine: Bool) {
        MainActor.assumeIsolated {
            panel.dataSource = isMine ? self : nil
            panel.delegate = isMine ? self : nil
        }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { previewable.count }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        let files = previewable
        return files.indices.contains(index) ? files[index] as NSURL : nil
    }

    /// The arrow keys keep moving through the files behind the window.
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, event.specialKey == .upArrow || event.specialKey == .downArrow else { return false }
        content?.keyView.keyDown(with: event)
        return true
    }
}
