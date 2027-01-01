import AppKit
import DeskCore
import DeskSystem
import QuickLookUI

/// Draws the selected file on the right of the window, with the Mac's own Quick Look.
@MainActor
final class PreviewPane: NSView {
    static let widths: ClosedRange<CGFloat> = 200...900
    /// Holding an arrow key must not load every file on the way.
    private static let pause = Duration.milliseconds(120)

    private let preview = QLPreviewView(frame: .zero, style: .normal)
    private let message = NSTextField(wrappingLabelWithString: "")
    private var subject: PreviewSubject?
    private var loading: Task<Void, Never>?

    init() {
        super.init(frame: .zero)
        message.alignment = .center
        message.textColor = .secondaryLabelColor
        message.translatesAutoresizingMaskIntoConstraints = false
        addSubview(message)
        var constraints = [
            widthAnchor.constraint(greaterThanOrEqualToConstant: Self.widths.lowerBound),
            widthAnchor.constraint(lessThanOrEqualToConstant: Self.widths.upperBound),
            message.topAnchor.constraint(equalTo: topAnchor, constant: 70),
            message.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            message.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
        ]
        if let preview {
            preview.autostarts = false
            preview.translatesAutoresizingMaskIntoConstraints = false
            addSubview(preview)
            constraints += [
                preview.topAnchor.constraint(equalTo: topAnchor, constant: 8),
                preview.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
                preview.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
                preview.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            ]
        }
        NSLayoutConstraint.activate(constraints)
        setAccessibilityLabel("Preview")
        textSizeChanged()
        show(.nothing)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PreviewPane is created in code") }

    var shownFile: URL? { preview?.previewItem?.previewItemURL }
    var shownMessage: String? { message.isHidden ? nil : message.stringValue }

    override func draw(_ dirtyRect: NSRect) {
        ExplorerTheme.content.setFill()
        dirtyRect.fill()
    }

    func textSizeChanged() { message.font = ExplorerText.font }

    /// Does nothing while the same file, unchanged on disk, stays selected.
    func show(_ new: PreviewSubject) {
        guard new != subject else { return }
        subject = new
        loading?.cancel()
        switch new {
        case .nothing: say("Select a file to preview it.")
        case .several(let count): say("\(count.formatted()) items selected.")
        case .insideArchive: say("Extract this file to preview it.")
        case .item(let item): load(item.url)
        }
    }

    private func load(_ file: URL) {
        loading = Task { [weak self] in
            try? await Task.sleep(for: Self.pause)
            guard !Task.isCancelled else { return }
            let needsDownload = await Task.detached { CloudFile.needsDownload(file) }.value
            guard !Task.isCancelled, let self else { return }
            if needsDownload { return say("This file is in iCloud and not on this Mac. Open it to download it.") }
            message.isHidden = true
            preview?.isHidden = false
            if shownFile == file { preview?.refreshPreviewItem() } else { preview?.previewItem = file as NSURL }
        }
    }

    /// Also stops a video or song that is playing.
    private func say(_ text: String) {
        preview?.previewItem = nil
        preview?.isHidden = true
        message.stringValue = text
        message.isHidden = false
    }
}
