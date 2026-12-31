import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Connects the window catalog, the saved pins and the bar.
@MainActor
final class TaskbarController {
    /// Apps take different times to close a window.
    private static let closeChecks = [Duration.milliseconds(300), .milliseconds(700), .seconds(2)]

    private let pins: TaskbarPins
    private let catalog = WindowCatalog.shared
    private let pictures = WindowPictures.shared
    private var subscription: CatalogSubscription?
    private let model = TaskbarModel()
    private let icons = AppIcons()
    private var list: TaskbarList
    private var panel: TaskbarPanel?
    private var previews: PreviewPanel?
    private var quitter: LastWindowQuitter?
    private var screenObserver: (any NSObjectProtocol)?

    init(settings: SettingsStore) throws {
        pins = TaskbarPins(settings: settings)
        list = TaskbarList(pins: try pins.load())
    }

    func start() {
        Displays.taskbarHeight = TaskbarPanel.height - TaskbarPanel.windowOverlap
        let previews = PreviewPanel(
            picture: { [pictures] in await pictures.picture(of: $0.id, isMinimised: $0.isMinimised) },
            choose: { [weak self] in self?.focus($0) },
            close: { [weak self] in self?.close($0) }
        )
        self.previews = previews
        model.click = { [weak self] in self?.clicked($0, at: $1) }
        model.hover = { [weak self] in self?.hovered($0, at: $1) }
        model.menu = { [weak self] in self?.menu(for: $0) ?? NSMenu() }
        let panel = TaskbarPanel(model: model)
        panel.orderFrontRegardless()
        self.panel = panel
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.panel?.fitToScreen() } }
        pins.observe { [weak self] in self?.reloadPins() }
        subscription = catalog.subscribe { [weak self] in self?.refresh() }
    }

    func stop() {
        subscription.map(catalog.unsubscribe)
        subscription = nil
        pins.stopObserving()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        previews?.hide()
        panel?.orderOut(nil)
        previews = nil
        panel = nil
        Displays.taskbarHeight = 0
    }

    private func refresh() {
        let isFullScreen = FullScreenSpace.isShowing()
        showPanel(!isFullScreen)
        let windows = catalog.windows
        list.update(windows: windows, activeWindow: catalog.activeWindow)
        publish()
        pictures.keepOnly(Set(windows.map(\.id)))
        remember(windows.first { $0.id == catalog.activeWindow })
        if !isFullScreen { trimTallWindows(windows) }
    }

    private func showPanel(_ visible: Bool) {
        guard let panel, panel.isVisible != visible else { return }
        if visible {
            panel.orderFrontRegardless()
        } else {
            previews?.hide()
            panel.orderOut(nil)
        }
    }

    private func publish() {
        model.buttons = list.items.map { TaskbarButton(item: $0, name: icons.name(of: $0.id), icon: icons.icon(of: $0.id)) }
        previews?.update(items: list.items)
    }

    /// Keeps a picture of the active window, so there is one to show after it is minimised.
    private func remember(_ window: TaskbarWindow?) {
        guard let window, !window.isMinimised else { return }
        Task { _ = await pictures.picture(of: window.id, isMinimised: false) }
    }

    private func trimTallWindows(_ windows: [TaskbarWindow]) {
        // Resizing under the user's pointer would fight the drag. The drag's end reports another change.
        guard NSEvent.pressedMouseButtons == 0 else { return }
        let layout = Displays.layout()
        guard let main = layout.displays.first(where: \.isMain) else { return }
        let area = layout.usableArea(of: main)
        for info in windows where !info.isMinimised {
            guard let window = catalog.window(info.id), let frame = window.frame,
                  let trimmed = TaskbarFit.trimmed(frame, area: area), !window.isFullScreen, window.isResizable else { continue }
            window.move(to: trimmed, inside: area)
        }
    }

    // MARK: Actions

    private func clicked(_ id: TaskbarItemID, at anchor: CGRect) {
        guard let item = list.items.first(where: { $0.id == id }) else { return }
        switch item.clickAction {
        case .launch: launch(id)
        case .activate(let window), .restore(let window): focus(window)
        case .minimise(let window):
            previews?.hide()
            Task {
                _ = await pictures.picture(of: window, isMinimised: false)
                catalog.window(window)?.setMinimised(true)
            }
        case .chooseWindow: previews?.show(item, name: icons.name(of: id), above: anchor)
        }
    }

    private func hovered(_ id: TaskbarItemID?, at anchor: CGRect) {
        guard let item = list.items.first(where: { $0.id == id }), !item.windows.isEmpty else {
            previews?.pointerLeft()
            return
        }
        previews?.pointerEntered(item, name: icons.name(of: item.id), above: anchor)
    }

    private func focus(_ id: WindowID) {
        previews?.hide()
        catalog.window(id)?.focus()
    }

    private func close(_ id: WindowID) {
        guard let window = catalog.window(id), let button = window.element.element(kAXCloseButtonAttribute) else { return }
        // Follows the red button: closing the last window quits the app.
        if quitter == nil { quitter = QuitExceptions.active.map(LastWindowQuitter.init) }
        quitter?.closeClicked(window)
        AXUIElementPerformAction(button.raw, kAXPressAction as CFString)
        Task {
            for delay in Self.closeChecks {
                try? await Task.sleep(for: delay)
                catalog.recheck(id)
            }
        }
    }

    private func launch(_ id: TaskbarItemID) {
        previews?.hide()
        Task {
            do { try await AppLauncher.open(id) } catch { show(error, for: id) }
        }
    }

    private func show(_ error: any Error, for id: TaskbarItemID) {
        let alert = NSAlert()
        alert.messageText = "\(icons.name(of: id)) could not be opened"
        alert.informativeText = switch error {
        case AppLaunchError.notInstalled: "The app is no longer on this Mac. You can unpin it from the taskbar."
        case AppLaunchError.profileMissing(let profile): "The browser has no profile named “\(profile)”."
        default: error.localizedDescription
        }
        NSApp.activate()
        alert.runModal()
    }

    private func menu(for id: TaskbarItemID) -> NSMenu {
        previews?.hide()
        let menu = NSMenu()
        let isPinned = list.pins.contains(id)
        menu.addItem(ActionMenuItem(isPinned ? "Unpin from Taskbar" : "Pin to Taskbar") { [weak self] in
            self?.setPinned(!isPinned, id)
        })
        if id.bundleID != QuitRule.finder, let exceptions = QuitExceptions.active {
            let keeps = exceptions.rule.keepsRunning(id.bundleID)
            menu.addItem(ActionMenuItem("Keep Running When Closed", checked: keeps) {
                do { try exceptions.setKeepsRunning(!keeps, for: id.bundleID) } catch { NSAlert(error: error).runModal() }
            })
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: id.bundleID)
        if id.bundleID != QuitRule.finder, !running.isEmpty {
            menu.addItem(.separator())
            // Profiles of one browser share a process, so quitting one quits all of them.
            menu.addItem(ActionMenuItem("Quit \(icons.name(of: TaskbarItemID(bundleID: id.bundleID)))") {
                running.forEach { $0.terminate() }
            })
        }
        return menu
    }

    private func setPinned(_ pinned: Bool, _ id: TaskbarItemID) {
        do {
            try pins.setPinned(pinned, id)
            reloadPins()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    private func reloadPins() {
        guard let saved = try? pins.load(), saved != list.pins else { return }
        list = TaskbarList(pins: saved)
        list.update(windows: catalog.windows, activeWindow: catalog.activeWindow)
        publish()
    }
}
