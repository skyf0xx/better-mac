import AppKit
import DeskCore
import SwiftUI

@MainActor
@Observable
final class SwitcherModel {
    struct Card: Identifiable {
        let window: TaskbarWindow
        let name: String
        let icon: NSImage
        var picture: CGImage?

        var id: WindowID { window.id }
        var title: String { window.title.isEmpty ? name : window.title }
    }

    var cards: [Card] = []
    var selected: WindowID?
    var layout = SwitcherLayout(count: 1, screen: .zero)
}

struct SwitcherView: View {
    let model: SwitcherModel
    let choose: (WindowID) -> Void

    var body: some View {
        let layout = model.layout
        LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(layout.cardWidth), spacing: SwitcherLayout.spacing), count: layout.columns),
            spacing: SwitcherLayout.spacing
        ) {
            ForEach(model.cards) { card in
                SwitcherCard(card: card, layout: layout, isSelected: card.id == model.selected) { choose(card.id) }
            }
        }
        .padding(SwitcherLayout.padding)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .fixedSize()
    }
}

private struct SwitcherCard: View {
    let card: SwitcherModel.Card
    let layout: SwitcherLayout
    let isSelected: Bool
    let choose: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(nsImage: card.icon).resizable().frame(width: 20, height: 20)
                Text(card.title).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .frame(height: SwitcherLayout.titleHeight - 8)
            Group {
                if let picture = card.picture {
                    Image(decorative: picture, scale: 2).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    Image(nsImage: card.icon).resizable().frame(width: 64, height: 64)
                }
            }
            .frame(width: layout.cardWidth - 16, height: layout.pictureHeight)
        }
        .padding(8)
        .frame(width: layout.cardWidth, height: layout.cardHeight)
        .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? Color.accentColor.opacity(0.25) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3))
        .overlay { ClickCatcher(click: choose) }
        .accessibilityElement()
        .accessibilityLabel("\(card.title), \(card.name)")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, choose)
    }
}
