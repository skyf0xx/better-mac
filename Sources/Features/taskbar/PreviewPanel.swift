import AppKit
import DeskCore
import SwiftUI

@MainActor
@Observable
final class PreviewModel {
    enum Picture {
        /// Its place is kept free.
        case loading
        /// The window has none, so the card is only a title.
        case missing
        case ready(CGImage)
    }

    struct Card: Identifiable {
        let window: TaskbarWindow
        var isActive = false
        var picture: Picture

        var id: WindowID { window.id }
    }

    /// The cards of one taskbar button.
    struct Page {
        let item: TaskbarItemID
        let name: String
        var cards: [Card]
        /// Empty places before the first card.
        var lead = 0
        /// All places, empty ones included.
        var places: Int

        init(item: TaskbarItemID, name: String, cards: [Card]) {
            self.item = item
            self.name = name
            self.cards = cards
            places = cards.count
        }

        /// Keeps the size of the page when cards go, so the pointer stays on a close button: the cards after a closed one
        /// move up to its place, or else the cards before it do.
        func replacing(_ new: [Card]) -> Page {
            let open = Set(new.map(\.id))
            var page = self
            page.cards = new
            page.lead += cards.reversed().prefix { !open.contains($0.id) }.count
            page.places = max(places, new.count)
            page.lead = min(page.lead, page.places - new.count)
            return page
        }
    }

    var page: Page?
    /// How far to the side a new page starts: positive when it comes from the right.
    var entry: CGFloat = 0
}

/// Shows a card for each window of one taskbar button.
@MainActor
final class PreviewPanel {
    private static let openDelay = Duration.milliseconds(350)
    /// Long enough to move the pointer from the button to the cards.
    private static let closeDelay = Duration.milliseconds(250)
    private static let gap: CGFloat = 8
    /// How far the panel rises as it opens, and drops as it goes.
    private static let rise: CGFloat = 16
    private static let slide: CGFloat = 40

    private let model = PreviewModel()
    private let panel: NSPanel
    private let host: NSHostingView<PreviewView>
    /// Never shown. It gives the final size of a page while the visible one is still moving.
    private let ruler = NSHostingView<PreviewPageView?>(rootView: nil)
    private let picture: (TaskbarWindow) async -> CGImage?
    private let peek: PeekPanel
    private var shown: TaskbarItemID?
    /// The last result for each window, so that a page seen before opens complete.
    private var pictures: [WindowID: PreviewModel.Picture] = [:]
    /// The middle of the button, from the left end of the taskbar.
    private var anchor: CGFloat = 0
    var barHeight = TaskbarSize.standard.barHeight
    private var timer: Task<Void, Never>?
    /// Cards that are sliding to a new place must not take a click meant for the one before.
    private var settled = ContinuousClock.now
    var isPointerInside = false

    init(
        picture: @escaping (TaskbarWindow) async -> CGImage?,
        fullSize: @escaping (WindowID) async -> PeekPanel.Shot?,
        choose: @escaping (WindowID) -> Void, close: @escaping (WindowID) -> Void
    ) {
        self.picture = picture
        peek = PeekPanel(shot: fullSize)
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        host = NSHostingView(rootView: PreviewView(model: model))
        // The panel sets the size. The cards would otherwise hold it open while it shrinks.
        host.sizingOptions = []
        panel.level = NSWindow.Level(rawValue: TaskbarPanel.stackLevel.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.contentView = host
        host.rootView.choose = { [weak self] in
            guard let self, settled <= .now else { return }
            choose($0)
        }
        host.rootView.close = { [model] id in
            // A card on its way out is already closed.
            if model.page?.cards.contains(where: { $0.id == id }) == true { close(id) }
        }
        host.rootView.hover = { [weak self] inside in
            self?.isPointerInside = inside
            if inside { self?.timer?.cancel() } else { self?.pointerLeft() }
        }
        host.rootView.peek = { [peek] window, inside in
            if inside { peek.pointerEntered(window) } else { peek.pointerLeft() }
        }
    }

    /// Opens after a pause, or at once when another button's previews are already open.
    func pointerEntered(_ item: TaskbarItem, name: String, above anchor: CGFloat) {
        timer?.cancel()
        guard shown != item.id else { return closeGaps() }
        guard shown == nil else { return show(item, name: name, above: anchor) }
        timer = Task { [weak self] in
            try? await Task.sleep(for: Self.openDelay)
            guard !Task.isCancelled else { return }
            self?.show(item, name: name, above: anchor)
        }
    }

    func pointerLeft() {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: Self.closeDelay)
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    /// Rises into view, or glides over from the button whose previews are showing.
    func show(_ item: TaskbarItem, name: String, above anchor: CGFloat) {
        timer?.cancel()
        peek.hide()
        let isOpen = shown != nil
        model.entry = isOpen && shown != item.id ? (anchor > self.anchor ? Self.slide : -Self.slide) : 0
        shown = item.id
        self.anchor = anchor
        withAnimation(isOpen ? PreviewMotion.animation : nil) { setPage(item, name: name) }
        guard let frame = target() else { return }
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.setFrame(frame.offsetBy(dx: 0, dy: -Self.rise), display: true)
        } else if !isOpen {
            // Still on its way out, perhaps above another button. It turns back from the height it has reached.
            let start = NSRect(origin: CGPoint(x: frame.minX, y: panel.frame.minY), size: frame.size)
            PreviewMotion.run(0) { panel.animator().setFrame(start, display: true) }
        }
        panel.ignoresMouseEvents = false
        panel.orderFrontRegardless()
        place()
        loadPictures(of: item.windows)
    }

    func hide() {
        timer?.cancel()
        peek.hide()
        guard shown != nil else { return }
        shown = nil
        isPointerInside = false
        panel.ignoresMouseEvents = true
        let end = (target() ?? panel.frame).offsetBy(dx: 0, dy: -Self.rise)
        PreviewMotion.run(PreviewMotion.dismissal) {
            panel.animator().setFrame(end, display: true)
            panel.animator().alphaValue = 0
        } then: { [weak self, panel] in
            // The previews can have opened again meanwhile.
            guard self?.shown == nil else { return }
            panel.orderOut(nil)
            self?.model.page = nil
        }
    }

    /// Follows windows that open or close while the previews are showing.
    func update(items: [TaskbarItem]) {
        let open = Set(items.flatMap(\.windows).map(\.id))
        pictures = pictures.filter { open.contains($0.key) }
        guard let shown, let page = model.page else { return }
        guard let item = items.first(where: { $0.id == shown }), !item.windows.isEmpty else { return hide() }
        let new = cards(of: item)
        guard item.windows != page.cards.map(\.window) || new.map(\.isActive) != page.cards.map(\.isActive) else { return }
        if let peeked = peek.shown, !open.contains(peeked) { peek.hide() }
        if new.count < page.cards.count { settled = .now + .seconds(PreviewMotion.duration(PreviewMotion.change)) }
        withAnimation(PreviewMotion.animation) {
            model.page = isPointerInside ? page.replacing(new) : PreviewModel.Page(item: item.id, name: page.name, cards: new)
        }
        place()
        loadPictures(of: item.windows)
    }

    /// Fits the panel to its cards again, once the pointer no longer needs them to hold still.
    private func closeGaps() {
        guard let page = model.page, page.places != page.cards.count else { return }
        withAnimation(PreviewMotion.animation) {
            model.page = PreviewModel.Page(item: page.item, name: page.name, cards: page.cards)
        }
        place()
    }

    private func setPage(_ item: TaskbarItem, name: String) {
        model.page = PreviewModel.Page(item: item.id, name: name, cards: cards(of: item))
    }

    private func cards(of item: TaskbarItem) -> [PreviewModel.Card] {
        // A lone window has nothing to be told apart from, so it is not marked.
        let marked = item.windows.count > 1 ? item.activeWindow : nil
        return item.windows.map {
            PreviewModel.Card(window: $0, isActive: $0.id == marked, picture: pictures[$0.id] ?? .loading)
        }
    }

    private func loadPictures(of windows: [TaskbarWindow]) {
        for window in windows {
            Task {
                let result = await picture(window).map(PreviewModel.Picture.ready) ?? .missing
                // Previews that are fading out keep their look.
                guard shown != nil, let index = model.page?.cards.firstIndex(where: { $0.id == window.id }) else { return }
                pictures[window.id] = result
                withAnimation(PreviewMotion.animation) { model.page?.cards[index].picture = result }
                place()
            }
        }
    }

    /// Moves the panel to where its page belongs, from wherever it is now.
    private func place() {
        guard let frame = target() else { return }
        PreviewMotion.run(PreviewMotion.change) {
            panel.animator().setFrame(frame, display: true)
            panel.animator().alphaValue = 1
        }
    }

    private func target() -> NSRect? {
        guard let screen = NSScreen.screens.first, let page = model.page else { return nil }
        ruler.rootView = PreviewPageView(page: page)
        let size = ruler.fittingSize
        let x = min(max(screen.frame.minX + anchor - size.width / 2, screen.frame.minX + Self.gap), screen.frame.maxX - size.width - Self.gap)
        return NSRect(x: x.rounded(), y: screen.frame.minY + barHeight + Self.gap, width: size.width, height: size.height)
    }
}
