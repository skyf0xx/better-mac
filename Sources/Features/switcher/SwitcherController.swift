import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Opens the switcher with Command-Tab, moves the selection, and activates a window when Command is released.
@MainActor
final class SwitcherController {
    /// A quick press switches windows without the switcher flashing up.
    private static let showDelay = Duration.milliseconds(90)
    private static let releaseCheck = Duration.milliseconds(150)

    private let apps: SwitcherApps
    private let catalog = WindowCatalog.shared
    private let pictures = WindowPictures.shared
    private let icons = AppIcons()
    private let model = SwitcherModel()
    private var panel: SwitcherPanel?
    private var subscription: CatalogSubscription?
    private var recent = RecentWindows()
    private var selection: SwitcherSelection?
    private var opening: Task<Void, Never>?
    private var releaseWatch: Task<Void, Never>?

    init(apps: SwitcherApps) {
        self.apps = apps
    }

    func start() {
        recent = RecentWindows(frontToBack: ScreenOrder.frontToBack())
        panel = SwitcherPanel(view: SwitcherView(model: model) { [weak self] in self?.choose($0) })
        subscription = catalog.subscribe { [weak self] in self?.catalogChanged() }
    }

    func stop() {
        close()
        subscription.map(catalog.unsubscribe)
        subscription = nil
        panel = nil
    }

    func handle(_ type: CGEventType, _ event: CGEvent) -> EventDecision {
        if type == .flagsChanged {
            if selection != nil, !event.flags.contains(.maskCommand) { commit() }
            return .pass
        }
        let key = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        guard selection != nil else {
            guard SwitcherKey.opens(key, flags: event.flags) else { return .pass }
            open(backwards: event.flags.contains(.maskShift))
            return .consume
        }
        switch SwitcherKey(key, flags: event.flags) {
        case .move(let move):
            selection?.move(move, columns: model.layout.columns)
            model.selected = selection?.selected
        case .cancel: close()
        case .other: break
        }
        // Other shortcuts, such as Command-Q, would reach the app behind the switcher.
        return .consume
    }

    private func catalogChanged() {
        if let active = catalog.activeWindow { recent.used(active) }
        guard selection != nil else { return }
        let open = Set(catalog.windows.map(\.id))
        guard selection?.keepOnly(open) == true else { return close() }
        model.selected = selection?.selected
        guard model.cards.contains(where: { !open.contains($0.id) }) else { return }
        model.cards.removeAll { !open.contains($0.id) }
        arrange()
        if panel?.isVisible == true { panel?.show() }
    }

    private func open(backwards: Bool) {
        let listed = catalog.windows.filter { !apps.exclusions.contains($0.item.bundleID) }
        let windows = Dictionary(uniqueKeysWithValues: listed.map { ($0.id, $0) })
        let order = recent.sorted(catalog.windows.map(\.id)).filter { windows[$0] != nil }
        selection = SwitcherSelection(windows: order, active: catalog.activeWindow, backwards: backwards)
        guard let selection else { return }
        model.selected = selection.selected
        model.cards = order.compactMap { windows[$0] }.map { window in
            SwitcherModel.Card(
                window: window, name: icons.name(of: window.item), icon: icons.icon(of: window.item),
                picture: pictures.remembered(window.id)
            )
        }
        arrange()
        opening = Task { [weak self] in
            try? await Task.sleep(for: Self.showDelay)
            guard !Task.isCancelled, let self else { return }
            panel?.show()
            loadPictures()
        }
        watchForRelease()
    }

    private func arrange() {
        model.layout = SwitcherLayout(count: model.cards.count, screen: SwitcherPanel.screenSize)
    }

    private func loadPictures() {
        for card in model.cards {
            Task {
                guard let picture = await pictures.picture(of: card.id, isMinimised: card.window.isMinimised),
                      let index = model.cards.firstIndex(where: { $0.id == card.id }) else { return }
                model.cards[index].picture = picture
            }
        }
    }

    /// macOS hides key events while a password field is active, so the release of Command can go unseen.
    private func watchForRelease() {
        releaseWatch = Task { [weak self] in
            var misses = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.releaseCheck)
                guard !Task.isCancelled else { return }
                misses = CommandKey.isHeld ? 0 : misses + 1
                if misses == 2 { self?.close() }
            }
        }
    }

    private func choose(_ id: WindowID) {
        selection?.select(id)
        commit()
    }

    private func commit() {
        guard let id = selection?.selected else { return }
        close()
        recent.used(id)
        // Activation talks to the other app, which must not hold up the key press being handled.
        Task { catalog.window(id)?.focus() }
    }

    private func close() {
        opening?.cancel()
        releaseWatch?.cancel()
        opening = nil
        releaseWatch = nil
        selection = nil
        panel?.hide()
        model.cards = []
    }
}
