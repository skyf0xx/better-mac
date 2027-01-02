import AppKit
import DeskCore

/// One tab: a pane, or two side by side.
@MainActor
final class ExplorerTab {
    let id = UUID()
    let view: NSSplitView = PaneSplitView()
    private var panes: [PaneController] = []
    private var activeIndex = 0

    init(pane: PaneController) {
        view.isVertical = true
        view.dividerStyle = .thin
        add(pane)
    }

    var active: PaneController { panes[activeIndex] }
    var all: [PaneController] { panes }
    var isSplit: Bool { panes.count > 1 }

    func activate(_ pane: PaneController) {
        guard let index = panes.firstIndex(where: { $0 === pane }) else { return }
        activeIndex = index
        mark()
    }

    func split(with pane: PaneController) {
        add(pane)
        view.layoutSubtreeIfNeeded()
        view.setPosition(view.bounds.width / 2, ofDividerAt: 0)
        activate(pane)
    }

    /// Keeps the active pane.
    func unsplit() {
        guard isSplit else { return }
        panes.remove(at: 1 - activeIndex).view.removeFromSuperview()
        activeIndex = 0
        mark()
    }

    private func add(_ pane: PaneController) {
        panes.append(pane)
        view.addArrangedSubview(pane.view)
    }

    private func mark() {
        panes.forEach { $0.isMarkedActive = isSplit && $0 === active }
    }
}
