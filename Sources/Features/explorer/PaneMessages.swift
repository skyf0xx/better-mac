import AppKit
import DeskRuntime
import DeskSystem

/// A strip above the files that says what just happened.
@MainActor
final class PaneNotice: NSStackView {
    private let label = NSTextField(wrappingLabelWithString: "")

    init() {
        super.init(frame: .zero)
        let icon = NSImageView(image: NSImage(systemSymbolName: "info.circle.fill", accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = .controlAccentColor
        setViews([icon, label], in: .leading)
        edgeInsets = NSEdgeInsets(top: 8, left: 14, bottom: 8, right: 14)
        wantsLayer = true
        layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.12).cgColor
        isHidden = true
        textSizeChanged()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneNotice is created in code") }

    func textSizeChanged() { label.font = ExplorerText.font }

    var text: String? {
        didSet {
            label.stringValue = text ?? ""
            isHidden = text == nil
        }
    }
}

/// Fills the pane when a folder is empty or cannot be read.
@MainActor
final class PanePlaceholder: NSStackView {
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let button = NSButton(title: "Open Privacy Settings…", target: nil, action: nil)

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        spacing = 8
        title.textColor = .secondaryLabelColor
        detail.textColor = .secondaryLabelColor
        detail.alignment = .center
        detail.preferredMaxLayoutWidth = 360
        button.target = self
        button.action = #selector(openSettings)
        setViews([title, detail, button], in: .center)
        isHidden = true
        textSizeChanged()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PanePlaceholder is created in code") }

    func textSizeChanged() {
        title.font = ExplorerText.font
        detail.font = ExplorerText.font
    }

    func showEmpty() { show("This folder is empty.", detail: "", offersSettings: false) }

    func showNoMatches(isSearching: Bool) {
        show(isSearching ? "Searching…" : "No items match your search.", detail: "", offersSettings: false)
    }

    func show(_ error: FolderError, name: String) {
        let reason = switch error {
        case .missing: "It no longer exists."
        case .blockedByPrivacy: "macOS privacy settings are keeping Explorer out. Turn on \(Product.name) under Full Disk Access, then reopen Explorer."
        case .noPermission: "Your user account does not have permission to open it."
        case .unreadable(let text): text
        }
        show("“\(name)” can’t be opened", detail: reason, offersSettings: error == .blockedByPrivacy)
    }

    private func show(_ text: String, detail reason: String, offersSettings: Bool) {
        title.stringValue = text
        detail.stringValue = reason
        detail.isHidden = reason.isEmpty
        button.isHidden = !offersSettings
        isHidden = false
    }

    @objc private func openSettings() { Permission.fullDiskAccess.openSettings() }
}
