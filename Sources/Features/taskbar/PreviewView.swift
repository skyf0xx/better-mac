import DeskCore
import SwiftUI

/// Fills the panel with glass and keeps the page in the middle of it, whatever size the panel has on the way.
struct PreviewView: View {
    let model: PreviewModel
    var choose: (WindowID) -> Void = { _ in }
    var close: (WindowID) -> Void = { _ in }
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
        CardGrid(lead: page.lead, places: page.places) {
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

    /// Empty places before the first card.
    let lead: Int
    let places: Int

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let card = cardSize(subviews)
        let columns = CGFloat(min(places, Self.perRow)), rows = CGFloat((places + Self.perRow - 1) / Self.perRow)
        return CGSize(
            width: columns * (card.width + Self.spacing) - Self.spacing, height: rows * (card.height + Self.spacing) - Self.spacing
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let size = cardSize(subviews)
        for (index, card) in subviews.enumerated() {
            let (row, column) = (index + lead).quotientAndRemainder(dividingBy: Self.perRow)
            let x = bounds.minX + CGFloat(column) * (size.width + Self.spacing)
            card.place(at: CGPoint(x: x, y: bounds.minY + CGFloat(row) * (size.height + Self.spacing)), proposal: .unspecified)
        }
    }

    private func cardSize(_ cards: Subviews) -> CGSize {
        cards.map { $0.sizeThatFits(.unspecified) }.reduce(.zero) {
            CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height))
        }
    }
}

private struct PreviewCard: View {
    private static let pictureSize = CGSize(width: 188, height: 118)

    let card: PreviewModel.Card
    let name: String
    let choose: () -> Void
    let close: () -> Void
    let peek: (Bool) -> Void
    @State private var isHovered = false
    @State private var isCloseHovered = false
    @State private var isPressed = false

    private var title: String { card.window.title.isEmpty ? name : card.window.title }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1).truncationMode(.tail)
                if case .missing = card.picture, card.window.isMinimised { minimisedMark }
            }
            .padding(.trailing, 28)
            .frame(height: 24)
            if case .missing = card.picture {} else { picture }
        }
        .padding(8)
        .frame(width: 204, alignment: .leading)
        .background(ButtonHighlight(level: isHovered ? .strong : .none))
        .overlay {
            RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(.tint.opacity(card.isActive ? 0.8 : 0), lineWidth: 1.5)
        }
        .onHoverAlways(followsLayout: true) {
            isHovered = $0
            peek($0)
        }
        // Both click areas are separate views, so the close button never also chooses the window.
        .overlay { ClickCatcher(click: choose, middleClick: close, press: { isPressed = $0 }) }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(card.window.isMinimised ? "Minimised" : card.isActive ? "Active" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, choose)
        .overlay(alignment: .topTrailing) { closeButton.padding(8) }
        .scaleEffect(isPressed ? 0.97 : 1)
        .animation(.easeOut(duration: PreviewMotion.duration(PreviewMotion.press)), value: isPressed)
    }

    private var picture: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4).fill(.primary.opacity(hasPicture ? 0 : 0.07))
            if case .ready(let picture) = card.picture {
                Image(decorative: picture, scale: 2).resizable().scaledToFit()
                    .frame(width: Self.pictureSize.width, height: Self.pictureSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .opacity(card.window.isMinimised ? 0.55 : 1)
                    .transition(.opacity)
            }
        }
        .frame(width: Self.pictureSize.width, height: Self.pictureSize.height)
        .overlay(alignment: .bottomLeading) {
            if card.window.isMinimised { minimisedMark.padding(6) }
        }
    }

    private var hasPicture: Bool {
        if case .ready = card.picture { true } else { false }
    }

    private var minimisedMark: some View {
        Text("Minimised").font(.system(size: 10, weight: .medium)).foregroundStyle(.white).fixedSize()
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(.black.opacity(0.55)))
    }

    private var closeButton: some View {
        Image(systemName: "xmark")
            .font(.system(size: 10, weight: .bold))
            .frame(width: 24, height: 24)
            .background(RoundedRectangle(cornerRadius: 5).fill(.red.opacity(isCloseHovered ? 0.85 : 0)))
            .foregroundStyle(isCloseHovered ? .white : .primary)
            .opacity(isHovered ? 1 : 0)
            // Takes clicks even while it is hidden: a card that has just slid here may not know of the pointer yet.
            .overlay { ClickCatcher(click: close, middleClick: close) }
            .onHoverAlways(followsLayout: true) { isCloseHovered = $0 }
            .accessibilityElement()
            .accessibilityLabel("Close window")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, close)
    }
}
