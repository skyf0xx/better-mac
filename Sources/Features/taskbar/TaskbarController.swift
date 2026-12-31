import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// Connects the window catalog, the saved pins and the bar.
@MainActor
final class TaskbarController {
    /// Apps take different times to close a window.
    private static let closeChecks = [Duration.milliseconds(300), .milliseconds(700), .seconds(2)]

    private static let openChecks = 30
    private static let openPause = Duration.milliseconds(100)

    private static let sizeKey = "taskbar-size"
    private static let gapsKey = "taskbar-gaps"
    private static let resizePause = Duration.milliseconds(250)

    private let settings: SettingsStore
    private let appMenu: () -> [NSMenuItem]
    private let pins: TaskbarPins
    private let catalog = WindowCatalog.shared
    private let pictures = WindowPictures.shared
    private var subscription: CatalogSubscription?
    private let model = TaskbarModel()
    private let icons = AppIcons()
    private let desktopPins: DesktopPins
    private var list: TaskbarList
    private var panel: TaskbarPanel?
    private var previews: PreviewPanel?
    private var quitter: LastWindowQuitter?
    private var screenObserver: (any NSObjectProtocol)?
    /// Set while the size is changing.
    private var areaBeforeResize: CGRect?
    private var resizeEnd: Task<Void, Never>?

    init(settings: SettingsStore, appMenu: @escaping () -> [NSMenuItem]) throws {
        self.settings = settings
        self.appMenu = appMenu
        pins = TaskbarPins(settings: settings)
        desktopPins = DesktopPins(settings: settings)
        // Unreadable gaps only close up the row.
        list = TaskbarList(pins: try pins.load(), gaps: (try? settings.load([TaskbarGap].self, for: Self.gapsKey)) ?? [])
        // An unreadable size is no reason to go without a taskbar.
        model.size = (try? settings.load(TaskbarSize.self, for: Self.sizeKey)) ?? .standard
    }

    func start() {
        let previews = PreviewPanel(
            picture: { [pictures] in await pictures.picture(of: $0.id, isMinimised: $0.isMinimised) },
            fullSize: { [pictures] in await pictures.fullSize(of: $0) },
            choose: { [weak self] in self?.focus($0) },
            close: { [weak self] in self?.close($0) }
        )
        self.previews = previews
        model.click = { [weak self] in self?.clicked($0) }
        model.hover = { [weak self] in self?.hovered($0) }
        model.dragged = { [weak self] in self?.dragged($0, $1) }
        model.menu = { [weak self] in self?.menu(for: $0) ?? NSMenu() }
        model.emptySpaceMenu = { [weak self] in self?.settingsMenu() ?? NSMenu() }
        let panel = TaskbarPanel(model: model)
        panel.orderFrontRegardless()
        self.panel = panel
        applySize()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.panel?.fitToScreen() } }
        model.downloads.willOpen = { [weak previews] in previews?.hide() }
        model.bin.start()
        desktopPins.start()
        pins.observe { [weak self] in self?.reloadPins() }
        subscription = catalog.subscribe { [weak self] in self?.refresh() }
    }

    func stop() {
        subscription.map(catalog.unsubscribe)
        subscription = nil
        pins.stopObserving()
        model.bin.stop()
        model.downloads.close()
        desktopPins.stop()
        resizeEnd?.cancel()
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
        model.bin.refresh()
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
            model.downloads.close()
            endDrag()
            panel.orderOut(nil)
        }
    }

    private func publish() {
        if let drag = model.drag, !list.items.contains(where: { $0.id == drag.id }) { model.drag = nil }
        model.gaps = list.gaps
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
        // Windows also wait for the end of a resize, so that maximised ones are still recognised then.
        guard NSEvent.pressedMouseButtons == 0, areaBeforeResize == nil, let area = mainArea() else { return }
        for info in windows where !info.isMinimised {
            guard let window = catalog.window(info.id), let frame = window.frame,
                  let trimmed = TaskbarFit.trimmed(frame, area: area), !window.isFullScreen, window.isResizable else { continue }
            window.move(to: trimmed, inside: area)
        }
    }

    // MARK: Size

    private func settingsMenu() -> NSMenu {
        previews?.hide()
        let menu = NSMenu()
        let size = NSMenuItem(title: "Taskbar Size", action: nil, keyEquivalent: "")
        size.submenu = TaskbarSizeMenu(size: model.size) { [weak self] in self?.setSize($0) }
        menu.addItem(size)
        appMenu().forEach(menu.addItem)
        return menu
    }

    /// The bar follows at once. Saving, and moving other apps' windows, waits until the slider rests.
    private func setSize(_ size: TaskbarSize) {
        guard size != model.size else { return }
        let old = areaBeforeResize ?? mainArea()
        areaBeforeResize = old
        model.size = size
        applySize()
        resizeEnd?.cancel()
        resizeEnd = Task { [weak self] in
            try? await Task.sleep(for: Self.resizePause)
            guard !Task.isCancelled else { return }
            self?.finishResize()
        }
    }

    private func finishResize() {
        let old = areaBeforeResize
        areaBeforeResize = nil
        do { try settings.save(model.size, for: Self.sizeKey) } catch { NSAlert(error: error).runModal() }
        guard let old, let new = mainArea() else { return }
        let windows = catalog.windows
        WindowPointerController.active?.refit(windows.compactMap { catalog.window($0.id) }, from: old, to: new)
        trimTallWindows(windows)
    }

    /// The part of the main display that windows can use.
    private func mainArea() -> CGRect? {
        let layout = Displays.layout()
        return layout.displays.first(where: \.isMain).map(layout.usableArea)
    }

    private func applySize() {
        previews?.hide()
        previews?.barHeight = model.size.barHeight
        model.downloads.close()
        model.downloads.barHeight = model.size.barHeight
        Displays.taskbarHeight = model.size.barHeight - TaskbarPanel.windowOverlap
        panel?.fitToScreen()
    }

    // MARK: Rearranging

    private func dragged(_ id: TaskbarItemID, _ drag: ClickCatcher.Drag) {
        switch drag {
        case .moved(let distance):
            guard let index = list.items.firstIndex(where: { $0.id == id }) else { return }
            previews?.hide()
            // The drag goes by what is shown, which on a crowded bar has fewer gaps. An app opening can trim them mid-drag.
            if list.gaps != model.row.gaps {
                list.setGaps(model.row.gaps)
                publish()
            }
            let row = model.row
            let start = model.drag?.start ?? row.left(of: index)
            let left = row.clamped(start + distance)
            model.drag = TaskbarModel.Drag(id: id, start: start, left: left)
            let target = row.index(nearest: left)
            guard target != row.place(of: index) else { return }
            list.move(id, to: target)
            publish()
        case .ended:
            endDrag()
        }
    }

    private func endDrag() {
        guard model.drag != nil else { return }
        model.drag = nil
        change { _ in }
    }

    // MARK: Actions

    private func clicked(_ id: TaskbarItemID) {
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
        case .chooseWindow: previews?.show(item, name: icons.name(of: id), above: anchor(of: id))
        }
    }

    /// The middle of a button.
    private func anchor(of id: TaskbarItemID) -> CGFloat {
        model.row.center(of: list.items.firstIndex { $0.id == id } ?? 0)
    }

    private func hovered(_ id: TaskbarItemID?) {
        guard model.drag == nil, !model.downloads.isOpen else { return }
        guard let item = list.items.first(where: { $0.id == id }), !item.windows.isEmpty else {
            previews?.pointerLeft()
            return
        }
        previews?.pointerEntered(item, name: icons.name(of: item.id), above: anchor(of: item.id))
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
            do {
                guard let desktop = desktopPins.profileDesktop(of: id) else { return try await AppLauncher.open(id) }
                try await desktopPins.open(id, on: desktop) { await focusFirstWindow(of: id) }
            } catch { show(error, for: id) }
        }
    }

    /// Waits for the window, because activating the browser earlier could show another desktop.
    private func focusFirstWindow(of id: TaskbarItemID) async {
        for _ in 0..<Self.openChecks {
            if let window = catalog.windows.first(where: { $0.item == id }) { return focus(window.id) }
            try? await Task.sleep(for: Self.openPause)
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
            self?.change { if isPinned { $0.unpin(id) } else { $0.pin(id) } }
        })
        let desktopItems = desktopPins.menuItems(for: id)
        if !desktopItems.isEmpty {
            menu.addItem(.separator())
            desktopItems.forEach(menu.addItem)
            menu.addItem(.separator())
        }
        if id.bundleID != QuitRule.finder, let exceptions = QuitExceptions.active {
            let keeps = exceptions.rule.keepsRunning(id.bundleID)
            menu.addItem(ActionMenuItem("Don’t Quit with Red Button", checked: keeps) {
                do { try exceptions.setKeepsRunning(!keeps, for: id.bundleID) } catch { NSAlert(error: error).runModal() }
            })
        }
        if let quit = quitAction(for: id.bundleID) {
            menu.addItem(.separator())
            // Profiles of one browser share a process, so quitting one quits all of them.
            menu.addItem(ActionMenuItem("Quit \(icons.name(of: TaskbarItemID(bundleID: id.bundleID)))") { quit() })
        }
        return menu
    }

    /// Nil when there is nothing to quit. macOS reopens Finder after a quit, so quitting it closes its windows.
    private func quitAction(for bundleID: String) -> (() -> Void)? {
        if bundleID == QuitRule.finder {
            let windows = catalog.windows.filter { $0.item.bundleID == bundleID }.map(\.id)
            guard !windows.isEmpty else { return nil }
            return { [weak self] in windows.forEach { self?.close($0) } }
        }
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard !running.isEmpty else { return nil }
        return { running.forEach { $0.terminate() } }
    }

    /// Changes the row and saves its pins, on top of what Explorer may have saved meanwhile.
    private func change(_ edit: (inout TaskbarList) -> Void) {
        do {
            let saved = try pins.load()
            var changed = list
            changed.followPins(saved)
            edit(&changed)
            if changed.pins != saved { try pins.save(changed.pins) }
            try settings.save(changed.pinGaps, for: Self.gapsKey)
            list = changed
            publish()
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    /// Runs after every save, so it does nothing when the row already matches.
    private func reloadPins() {
        guard let saved = try? pins.load(), saved != list.pins else { return }
        change { _ in }
    }
}
