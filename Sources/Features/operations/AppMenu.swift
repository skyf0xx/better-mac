import AppKit
import DeskCore
import DeskRuntime
import DeskSystem

/// The parts of the right-click menu that only apps have.
@MainActor
enum AppMenu {
    static func items(for app: AppBundle, pane: PaneController, pins: TaskbarPins) -> [NSMenuItem] {
        let contents = ActionMenuItem("Show package contents") { pane.go(to: .at(app.url)) }
        contents.image = NSImage(systemSymbolName: "shippingbox", accessibilityDescription: nil)
        return [app.bundleID.map { pinItem(TaskbarItemID(bundleID: $0), pins: pins, pane: pane) }, contents].compactMap(\.self)
    }

    private static func pinItem(_ id: TaskbarItemID, pins: TaskbarPins, pane: PaneController) -> NSMenuItem {
        let isPinned = (try? pins.load().contains(id)) == true
        let item = ActionMenuItem(isPinned ? "Unpin from taskbar" : "Pin to taskbar") {
            do { try pins.setPinned(!isPinned, id) } catch {
                if let window = pane.view.window { NSAlert(error: error).beginSheetModal(for: window) }
            }
        }
        item.image = NSImage(systemSymbolName: isPinned ? "pin.slash" : "pin", accessibilityDescription: nil)
        return item
    }
}
