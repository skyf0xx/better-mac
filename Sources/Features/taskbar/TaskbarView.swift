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
    struct Drag {
        let id: TaskbarItemID
        let start: CGFloat
        /// Where the left side of the button is now.
        var left: CGFloat
    }

    var buttons: [TaskbarButton] = []
    var size = TaskbarSize.standard
    var drag: Drag?
    var width: CGFloat = 0
    let bin = TaskbarBin()
    let downloads = TaskbarDownloads()
    /// The right end belongs to Downloads and the Recycle Bin.
    var row: TaskbarRow { TaskbarRow(size: size, count: buttons.count, width: width - 2 * size.buttonSize.width - Self.endMargin) }
    static let endMargin: CGFloat = 6

    @ObservationIgnored var click: (TaskbarItemID) -> Void = { _ in }
    @ObservationIgnored var hover: (TaskbarItemID?) -> Void = { _ in }
    @ObservationIgnored var dragged: (TaskbarItemID, ClickCatcher.Drag) -> Void = { _, _ in }
    @ObservationIgnored var menu: (TaskbarItemID) -> NSMenu = { _ in NSMenu() }
    @ObservationIgnored var emptySpaceMenu: () -> NSMenu = { NSMenu() }
}

struct TaskbarView: View {
    let model: TaskbarModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let motion: Animation? = reduceMotion ? nil : .snappy(duration: 0.22)
        ZStack(alignment: .leading) {
            ClickCatcher(menuPlace: .pointer, menu: { model.emptySpaceMenu() })
            ForEach(Array(model.buttons.enumerated()), id: \.element.id) { index, button in
                let isDragged = model.drag?.id == button.id
                let left = isDragged ? model.drag?.left ?? 0 : model.row.left(of: index)
                TaskbarButtonView(button: button, isDragged: isDragged, model: model)
                    .offset(x: left)
                    // A dragged button stays under the pointer; the others glide.
                    .animation(isDragged ? nil : motion, value: left)
                    .zIndex(isDragged ? 1 : 0)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(alignment: .trailing) {
            HStack(spacing: 0) {
                TaskbarDownloadsView(downloads: model.downloads, size: model.size)
                TaskbarBinView(bin: model.bin, size: model.size)
            }
            .padding(.trailing, TaskbarModel.endMargin)
        }
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.35)).frame(height: 0.5) }
        .animation(motion, value: Set(model.buttons.map(\.id)))
    }
}

/// The light plate behind a button. A dark one would disappear on glass.
struct ButtonHighlight: View {
    enum Level { case none, hover, active, strong }

    let level: Level
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white.opacity(opacity))
    }

    private var opacity: Double {
        let light = switch level {
        case .none: 0.0
        case .hover: 0.08
        case .active: 0.12
        case .strong: 0.2
        }
        return colorScheme == .dark ? light * 0.5 : light
    }
}

private struct TaskbarButtonView: View {
    let button: TaskbarButton
    let isDragged: Bool
    let model: TaskbarModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    private var iconSize: CGFloat { model.row.iconSize }
    /// Relative to the small taskbar.
    private var scale: CGFloat { iconSize / TaskbarSize.small.iconSize }

    var body: some View {
        Image(nsImage: button.icon)
            .resizable()
            .frame(width: iconSize, height: iconSize)
            .overlay(alignment: .bottomTrailing) { profileBadge }
            .frame(width: model.row.buttonWidth, height: model.size.buttonSize.height)
            .background(ButtonHighlight(level: highlight))
            .overlay(alignment: .bottom) { indicator }
            .contentShape(Rectangle())
            .onHoverAlways { inside in
                isHovered = inside
                model.hover(inside ? button.id : nil)
            }
            .overlay {
                ClickCatcher(
                    click: { model.click(button.id) }, drag: { model.dragged(button.id, $0) }, menu: { model.menu(button.id) }
                )
            }
            .accessibilityElement()
            .accessibilityLabel(button.name)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.click(button.id) }
    }

    private var highlight: ButtonHighlight.Level {
        if isDragged || (button.item.isActive && isHovered) { return .strong }
        if button.item.isActive { return .active }
        return isHovered ? .hover : .none
    }

    /// A long line for the active app, a short one for other open apps, none for a pin that is not open.
    @ViewBuilder private var indicator: some View {
        if !button.item.windows.isEmpty {
            HStack(spacing: 2) {
                Capsule().frame(width: (button.item.isActive ? 18 : 6) * scale, height: 3)
                if button.item.windows.count > 1 { Capsule().frame(width: 4 * scale, height: 3) }
            }
            .foregroundStyle(button.item.isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(dotColor))
            .padding(.bottom, 1)
        }
    }

    /// A fixed color, because glass fades the system's text colors.
    private var dotColor: Color { colorScheme == .dark ? .white.opacity(0.8) : .black.opacity(0.7) }

    @ViewBuilder private var profileBadge: some View {
        if let initial = button.id.profile?.first {
            Text(String(initial).uppercased())
                .font(.system(size: 9 * scale, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 14 * scale, height: 14 * scale)
                .background(Circle().fill(.tint))
                .offset(x: 3 * scale, y: 2)
        }
    }
}
