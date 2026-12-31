import SwiftUI

/// The search box beside the address bar.
struct SearchBox: View {
    let model: ChromeModel
    let actions: ChromeActions
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            TextField(model.searchPrompt, text: Binding(get: { model.searchText }, set: { actions.search($0) }))
                .textFieldStyle(.plain).font(.system(size: ExplorerText.points(13)))
                .focused($isFocused)
                .onSubmit(actions.finishSearch)
                .onExitCommand {
                    actions.search("")
                    actions.returnToFiles()
                }
                .accessibilityLabel("Search")
            if model.searchText.isEmpty {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
            } else {
                ChromeButton(symbol: "xmark", title: "Clear search", side: 22) { actions.search("") }
            }
        }
        .padding(.leading, 10).padding(.trailing, model.searchText.isEmpty ? 10 : 5)
        .frame(width: 230, height: 32)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(ExplorerTheme.field)))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color(ExplorerTheme.line)))
        .overlay(alignment: .bottom) {
            if isFocused { Color(ExplorerTheme.accent).frame(height: 2).clipShape(Capsule()).padding(.horizontal, 2) }
        }
    }
}
