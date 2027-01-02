import AppKit
import DeskCore
import SwiftUI

@MainActor
@Observable
final class PreviewModel {
    struct Card: Identifiable {
        let window: TaskbarWindow
        var picture: CGImage?

        var id: WindowID { window.id }
    }

    var name = ""
    var cards: [Card] = []
}

/// Shows a card for each window of one taskbar button.
@MainActor
final class PreviewPanel {
    private static let openDelay = Duration.milliseconds(350)
    /// Long enough to move the pointer from the button to the cards.
    private static let closeDelay = Duration.milliseconds(250)
    private static let gap: CGFloat = 8
    /// How long a closed window's card, or the last of them with its panel, takes to go.
    private static let removal = 0.18

    private let model = PreviewModel()
    private let panel: NSPanel
    private let host: NSHostingView<PreviewView>
    private let picture: (TaskbarWindow) async -> CGImage?
    private let peek: PeekPanel
    private var shown: TaskbarItemID?
    /// The middle of the button, from the left end of the taskbar.
    private var anchor: CGFloat = 0
    var barHeight = TaskbarSize.standard.barHeight
    private var timer: Task<Void, Never>?
    /// The panel keeps its size while a card leaves, so the card is not cut off.
    private var isRemoving = false

    init(
        picture: @escaping (TaskbarWindow) async -> CGImage?,
        fullSize: @escaping (WindowID) async -> PeekPanel.Shot?,
        choose: @escaping (WindowID) -> Void, close: @escaping (WindowID) -> Void
    ) {
        self.picture = picture
        peek = PeekPanel(shot: fullSize)
        panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        host = NSHostingView(rootView: PreviewView(model: model, choose: choose, close: close))
        panel.level = NSWindow.Level(rawValue: TaskbarPanel.stackLevel.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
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

    func show(_ item: TaskbarItem, name: String, above anchor: CGFloat) {
        timer?.cancel()
        peek.hide()
        shown = item.id
        self.anchor = anchor
        model.name = name
        isRemoving = false
        fill(item.windows)
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    func hide() {
        timer?.cancel()
        shown = nil
        peek.hide()
        panel.orderOut(nil)
    }

    /// Follows windows that open or close while the previews are showing.
    func update(items: [TaskbarItem]) {
        guard let shown else { return }
        guard let item = items.first(where: { $0.id == shown }), !item.windows.isEmpty else { return fadeOut() }
        guard item.windows != model.cards.map(\.window) else { return }
        let open = Set(item.windows.map(\.id))
        fill(item.windows, removing: model.cards.contains { !open.contains($0.id) })
    }

    /// Hides after the last window closes.
    private func fadeOut() {
        timer?.cancel()
        shown = nil
        peek.hide()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.removal
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            // The previews can have opened again meanwhile.
            MainActor.assumeIsolated {
                if self?.shown == nil { self?.panel.orderOut(nil) }
            }
        }
    }

    private func fill(_ windows: [TaskbarWindow], removing: Bool = false) {
        let known = Dictionary(uniqueKeysWithValues: model.cards.map { ($0.id, $0.picture) })
        if let peeked = peek.shown, !windows.contains(where: { $0.id == peeked }) { peek.hide() }
        let cards = windows.map { PreviewModel.Card(window: $0, picture: known[$0.id] ?? nil) }
        if removing {
            isRemoving = true
            withAnimation(.easeOut(duration: Self.removal)) {
                model.cards = cards
            } completion: { [weak self] in
                self?.isRemoving = false
                if self?.shown != nil { self?.place() }
            }
        } else {
            model.cards = cards
            place()
        }
        for window in windows {
            Task {
                let image = await picture(window)
                guard let index = model.cards.firstIndex(where: { $0.id == window.id }) else { return }
                model.cards[index].picture = image
                place()
            }
        }
    }

    private func place() {
        guard !isRemoving, let screen = NSScreen.screens.first else { return }
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize
        let x = min(max(screen.frame.minX + anchor - size.width / 2, screen.frame.minX + Self.gap), screen.frame.maxX - size.width - Self.gap)
        panel.setFrame(NSRect(x: x, y: screen.frame.minY + barHeight + Self.gap, width: size.width, height: size.height), display: true)
    }
}

struct PreviewView: View {
    let model: PreviewModel
    let choose: (WindowID) -> Void
    let close: (WindowID) -> Void
    var hover: (Bool) -> Void = { _ in }
    /// The pointer came onto a card, or left it.
    var peek: (TaskbarWindow, Bool) -> Void = { _, _ in }

    /// Windows beyond one row wrap, so an app with many stays on screen.
    private static let perRow = 6

    var body: some View {
        let columns = Array(repeating: GridItem(.fixed(204), spacing: 6), count: min(max(model.cards.count, 1), Self.perRow))
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(model.cards) { card in
                PreviewCard(
                    card: card, name: model.name, choose: { choose(card.id) }, close: { close(card.id) },
                    peek: { peek(card.window, $0) }
                )
                .transition(.asymmetric(insertion: .identity, removal: .scale(scale: 0.8).combined(with: .opacity)))
            }
        }
        .padding(8)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .fixedSize()
        .onHoverAlways(hover)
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
            if let picture = card.picture {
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
