import AppKit
import DeskCore
import SwiftUI

struct TaskbarButton: Identifiable {
    let item: TaskbarItem
    let name: String
    let icon: NSImage

    var id: TaskbarItemID { item.id }
}

@MainActor
@Observable
final class TaskbarModel {
    var buttons: [TaskbarButton] = []
    /// Frames passed to these are in the taskbar's own coordinates.
    @ObservationIgnored var click: (TaskbarItemID, CGRect) -> Void = { _, _ in }
    @ObservationIgnored var hover: (TaskbarItemID?, CGRect) -> Void = { _, _ in }
    @ObservationIgnored var menu: (TaskbarItemID) -> NSMenu = { _ in NSMenu() }
}

struct TaskbarView: View {
    let model: TaskbarModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(model.buttons) { TaskbarButtonView(button: $0, model: model) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) { Divider() }
        .coordinateSpace(.named("taskbar"))
        .animation(.easeOut(duration: 0.15), value: model.buttons.map(\.id))
    }
}

private struct TaskbarButtonView: View {
    let button: TaskbarButton
    let model: TaskbarModel
    @State private var isHovered = false
    @State private var frame = CGRect.zero

    var body: some View {
        Image(nsImage: button.icon)
            .resizable()
            .frame(width: 30, height: 30)
            .overlay(alignment: .bottomTrailing) { profileBadge }
            .frame(width: 46, height: 42)
            .background(RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(fill)))
            .overlay(alignment: .bottom) { indicator }
            .contentShape(Rectangle())
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("taskbar")) } action: { frame = $0 }
            .onHoverAlways { inside in
                isHovered = inside
                model.hover(inside ? button.id : nil, frame)
            }
            .overlay { ClickCatcher(click: { model.click(button.id, frame) }, menu: { model.menu(button.id) }) }
            .accessibilityElement()
            .accessibilityLabel(button.name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.click(button.id, frame) }
    }

    private var fill: Double {
        if button.item.isActive { return isHovered ? 0.2 : 0.14 }
        return isHovered ? 0.09 : 0
    }

    /// A long line for the active app, a short one for other open apps, none for a pin that is not open.
    @ViewBuilder private var indicator: some View {
        if !button.item.windows.isEmpty {
            HStack(spacing: 2) {
                Capsule().frame(width: button.item.isActive ? 18 : 6, height: 3)
                if button.item.windows.count > 1 { Capsule().frame(width: 4, height: 3) }
            }
            .foregroundStyle(button.item.isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .padding(.bottom, 1)
        }
    }

    @ViewBuilder private var profileBadge: some View {
        if let initial = button.id.profile?.first {
            Text(String(initial).uppercased())
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 14, height: 14)
                .background(Circle().fill(.tint))
                .offset(x: 3, y: 2)
        }
    }
}

/// Handles the first click in a window that never becomes active, which SwiftUI buttons can miss.
private struct ClickCatcher: NSViewRepresentable {
    let click: () -> Void
    let menu: () -> NSMenu

    func makeNSView(context: Context) -> CatcherView { CatcherView() }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.click = click
        view.makeMenu = menu
    }

    final class CatcherView: NSView {
        var click: () -> Void = {}
        var makeMenu: () -> NSMenu = { NSMenu() }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) {}

        override func mouseUp(with event: NSEvent) {
            if bounds.contains(convert(event.locationInWindow, from: nil)) { click() }
        }

        override func rightMouseDown(with event: NSEvent) {
            makeMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY + 6), in: self)
        }
    }
}
