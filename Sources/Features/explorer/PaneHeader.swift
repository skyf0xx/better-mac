import AppKit
import DeskCore

/// The row above a folder: back, forward, up, breadcrumbs and the view switch.
@MainActor
final class PaneHeader: NSView {
    struct Actions {
        var back: () -> Void
        var forward: () -> Void
        var up: () -> Void
        var go: (URL) -> Void
        var setMode: (FolderViewMode) -> Void
    }

    static let height: CGFloat = 40
    private let actions: Actions
    private let back = NSButton()
    private let forward = NSButton()
    private let up = NSButton()
    private let path = NSPathControl()
    private let modes = NSSegmentedControl()
    private let marker = NSBox()

    init(actions: Actions) {
        self.actions = actions
        super.init(frame: .zero)
        for (button, symbol, title, action) in [
            (back, "chevron.left", "Back", #selector(goBack)), (forward, "chevron.right", "Forward", #selector(goForward)),
            (up, "arrow.up", "Up One Folder", #selector(goUp)),
        ] {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
            button.toolTip = title
            button.bezelStyle = .accessoryBarAction
            button.isBordered = true
            button.target = self
            button.action = action
            button.widthAnchor.constraint(equalToConstant: 28).isActive = true
        }
        path.pathStyle = .standard
        path.isEditable = false
        path.target = self
        path.action = #selector(crumbClicked)
        path.focusRingType = .none
        path.setAccessibilityLabel("Folder path")
        path.setContentHuggingPriority(.defaultLow, for: .horizontal)
        path.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        modes.segmentCount = 2
        for (index, symbol, title) in [(0, "list.bullet", "List"), (1, "square.grid.2x2", "Icons")] {
            modes.setImage(NSImage(systemSymbolName: symbol, accessibilityDescription: title), forSegment: index)
            modes.setToolTip(title, forSegment: index)
        }
        modes.trackingMode = .selectOne
        modes.target = self
        modes.action = #selector(modeChosen)
        marker.boxType = .custom
        marker.borderWidth = 0
        marker.fillColor = .controlAccentColor
        marker.isHidden = true

        let row = NSStackView(views: [back, forward, up, path, modes])
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: 0, left: 10, bottom: 0, right: 10)
        for part in [row, marker] {
            part.translatesAutoresizingMaskIntoConstraints = false
            addSubview(part)
            part.leadingAnchor.constraint(equalTo: leadingAnchor).isActive = true
            part.trailingAnchor.constraint(equalTo: trailingAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: Self.height),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor),
            marker.bottomAnchor.constraint(equalTo: bottomAnchor),
            marker.heightAnchor.constraint(equalToConstant: 2),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PaneHeader is created in code") }

    /// Marks this pane as the one the sidebar and menus act on.
    var showsMarker: Bool {
        get { !marker.isHidden }
        set { marker.isHidden = !newValue }
    }

    func show(history: BrowserHistory, trail: [(url: URL, name: String)], mode: FolderViewMode) {
        back.isEnabled = history.canGoBack
        forward.isEnabled = history.canGoForward
        up.isEnabled = trail.count > 1
        modes.selectedSegment = mode == .list ? 0 : 1
        crumbs = trail.map(\.url)
        path.pathItems = trail.enumerated().map { index, crumb in
            let item = NSPathControlItem()
            item.title = crumb.name
            // Only the drive has an icon, which leaves more room for names.
            if index == 0 {
                let icon = NSWorkspace.shared.icon(forFile: crumb.url.path)
                icon.size = NSSize(width: 16, height: 16)
                item.image = icon
            }
            return item
        }
    }

    private var crumbs: [URL] = []

    @objc private func goBack() { actions.back() }
    @objc private func goForward() { actions.forward() }
    @objc private func goUp() { actions.up() }
    @objc private func modeChosen() { actions.setMode(modes.selectedSegment == 0 ? .list : .icons) }

    @objc private func crumbClicked() {
        guard let clicked = path.clickedPathItem, let index = path.pathItems.firstIndex(of: clicked) else { return }
        actions.go(crumbs[index])
    }
}
