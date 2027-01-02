import AppKit
import DeskCore
import SwiftUI

/// How the previews move. Every part of one change uses the same time and curve, so the cards stay in step with the panel.
@MainActor
enum PreviewMotion {
    static let change = 0.35
    static let dismissal = 0.25
    /// Above 1, everything plays slower. Only the playground changes it.
    static var slowdown = 1.0

    static func duration(_ seconds: Double) -> Double {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : seconds * slowdown
    }

    /// For the cards.
    static var animation: Animation? {
        let time = duration(change)
        return time > 0 ? .timingCurve(0.3, 0, 0.2, 1, duration: time) : nil
    }

    /// For the panel.
    static func run(_ seconds: Double, _ changes: () -> Void, then finish: @escaping @MainActor () -> Void = {}) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration(seconds)
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0, 0.2, 1)
            changes()
        } completionHandler: {
            MainActor.assumeIsolated(finish)
        }
    }
}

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
        var picture: Picture

        var id: WindowID { window.id }
    }

    /// The cards of one taskbar button.
    struct Page {
        let item: TaskbarItemID
        let name: String
        var cards: [Card]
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

    init(
        picture: @escaping (TaskbarWindow) async -> CGImage?,
        fullSize: @escaping (WindowID) async -> PeekPanel.Shot?,
        choose: @escaping (WindowID) -> Void, close: @escaping (WindowID) -> Void
    ) {
        self.picture = picture
        peek = PeekPanel(shot: fullSize)
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        host = NSHostingView(rootView: PreviewView(model: model, choose: choose, close: close))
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
        host.rootView.hover = { [weak self] inside in
            if inside { self?.timer?.cancel() } else { self?.pointerLeft() }
        }
        host.rootView.peek = { [peek] window, inside in
            if inside { peek.pointerEntered(window) } else { peek.pointerLeft() }
        }
    }

    /// Opens after a pause, or at once when another button's previews are already open.
    func pointerEntered(_ item: TaskbarItem, name: String, above anchor: CGFloat) {
        timer?.cancel()
        guard shown != item.id else { return }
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
        guard item.windows != page.cards.map(\.window) else { return }
        if let peeked = peek.shown, !open.contains(peeked) { peek.hide() }
        withAnimation(PreviewMotion.animation) { setPage(item, name: page.name) }
        place()
        loadPictures(of: item.windows)
    }

    private func setPage(_ item: TaskbarItem, name: String) {
        let cards = item.windows.map { PreviewModel.Card(window: $0, picture: pictures[$0.id] ?? .loading) }
        model.page = PreviewModel.Page(item: item.id, name: name, cards: cards)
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

/// Fills the panel with glass and keeps the page in the middle of it, whatever size the panel has on the way.
struct PreviewView: View {
    let model: PreviewModel
    let choose: (WindowID) -> Void
    let close: (WindowID) -> Void
    var hover: (Bool) -> Void = { _ in }
    /// The pointer came onto a card, or left it.
    var peek: (TaskbarWindow, Bool) -> Void = { _, _ in }

    var body: some View {
        ZStack(alignment: .bottom) {
            if let page = model.page {
                PreviewPageView(page: page, choose: choose, close: close, peek: peek)
                    .id(page.item)
                    .transition(.asymmetric(insertion: .offset(x: model.entry).combined(with: .opacity), removal: .opacity))
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .bottom)
        .clipShape(.rect(cornerRadius: 16))
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .onHoverAlways(hover)
    }
}

struct PreviewPageView: View {
    let page: PreviewModel.Page
    var choose: (WindowID) -> Void = { _ in }
    var close: (WindowID) -> Void = { _ in }
    var peek: (TaskbarWindow, Bool) -> Void = { _, _ in }

    var body: some View {
        CardGrid {
            ForEach(page.cards) { card in
                PreviewCard(
                    card: card, name: page.name, choose: { choose(card.id) }, close: { close(card.id) },
                    peek: { peek(card.window, $0) }
                )
                .transition(.scale(scale: 0.8).combined(with: .opacity))
            }
        }
        .padding(8)
        .fixedSize()
    }
}

/// Rows of cards. Unlike a lazy grid, it knows its exact size before it is on screen.
private struct CardGrid: Layout {
    /// Windows beyond one row wrap, so an app with many stays on screen.
    private static let perRow = 6
    private static let spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (card, frame) in zip(subviews, frames(subviews)) {
            card.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func frames(_ cards: Subviews) -> [CGRect] {
        var frames: [CGRect] = []
        var corner = CGPoint.zero, rowHeight: CGFloat = 0
        for (index, card) in cards.enumerated() {
            if index > 0, index.isMultiple(of: Self.perRow) {
                corner = CGPoint(x: 0, y: corner.y + rowHeight + Self.spacing)
                rowHeight = 0
            }
            let size = card.sizeThatFits(.unspecified)
            frames.append(CGRect(origin: corner, size: size))
            corner.x += size.width + Self.spacing
            rowHeight = max(rowHeight, size.height)
        }
        return frames
    }
}

private struct PreviewCard: View {
    let card: PreviewModel.Card
    let name: String
    let choose: () -> Void
    let close: () -> Void
    let peek: (Bool) -> Void
    @State private var isHovered = false
    @State private var isCloseHovered = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(card.window.title.isEmpty ? name : card.window.title)
                .font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.tail)
                .padding(.trailing, 28)
                .frame(height: 24)
            switch card.picture {
            case .loading: Color.clear.frame(width: 188, height: 118)
            case .missing: EmptyView()
            case .ready(let picture):
                Image(decorative: picture, scale: 2).resizable().scaledToFit()
                    .frame(width: 188, height: 118).clipShape(RoundedRectangle(cornerRadius: 4))
            }
        }
        .padding(8)
        .frame(width: 204, alignment: .leading)
        .background(ButtonHighlight(level: isHovered ? .strong : .none))
        .onHoverAlways {
            isHovered = $0
            peek($0)
        }
        // Both click areas are separate views, so the close button never also chooses the window.
        .overlay { ClickCatcher(click: choose) }
        .accessibilityElement()
        .accessibilityLabel(card.window.title.isEmpty ? name : card.window.title)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, choose)
        .overlay(alignment: .topTrailing) { closeButton.padding(8) }
    }

    private var closeButton: some View {
        Image(systemName: "xmark")
            .font(.system(size: 10, weight: .bold))
            .frame(width: 24, height: 24)
            .background(RoundedRectangle(cornerRadius: 5).fill(.red.opacity(isCloseHovered ? 0.85 : 0)))
            .foregroundStyle(isCloseHovered ? .white : .primary)
            .overlay { ClickCatcher(click: close) }
            .onHoverAlways { isCloseHovered = $0 }
            .opacity(isHovered ? 1 : 0)
            .accessibilityElement()
            .accessibilityLabel("Close window")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, close)
    }
}
