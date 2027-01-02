import AppKit
@testable import DeskCore
@testable import DeskFeatures
import SwiftUI

/// The real preview panel above a row of made-up apps. It reads and changes nothing outside itself.
@MainActor
@Observable
final class Playground {
    struct App: Identifiable {
        let name: String
        let symbol: String
        let color: NSColor
        /// Where its button sits, as a share of the screen's width.
        let place: CGFloat
        let windows: Int
        var hasPictures = true

        var id: TaskbarItemID { TaskbarItemID(bundleID: name) }
    }

    static let apps = [
        App(name: "Edge of screen", symbol: "arrow.left.to.line", color: .systemTeal, place: 0.03, windows: 2),
        App(name: "One", symbol: "1.circle.fill", color: .systemBlue, place: 0.38, windows: 1),
        App(name: "Three", symbol: "3.circle.fill", color: .systemGreen, place: 0.42, windows: 3),
        App(name: "Slow pictures", symbol: "2.circle.fill", color: .systemOrange, place: 0.46, windows: 2),
        App(name: "Eight", symbol: "8.circle.fill", color: .systemPurple, place: 0.5, windows: 8),
        App(name: "No pictures", symbol: "textformat", color: .systemGray, place: 0.54, windows: 2, hasPictures: false),
        App(name: "Other edge", symbol: "arrow.right.to.line", color: .systemPink, place: 0.97, windows: 1),
    ]

    private static let barHeight: CGFloat = 64
    /// Leaves the installed taskbar uncovered.
    private static let bottom: CGFloat = 110
    /// Real windows take about this long.
    private static let pictureDelay = Duration.milliseconds(120)
    private static let slowPictureDelay = Duration.milliseconds(1200)
    private static let closingDelay = Duration.milliseconds(150)
    static let slow = 5.0

    private(set) var items: [TaskbarItem] = []
    var isSlow = false { didSet { PreviewMotion.slowdown = isSlow ? Self.slow : 1 } }
    let width = NSScreen.screens.first?.frame.width ?? 1440
    @ObservationIgnored private var previews: PreviewPanel?
    @ObservationIgnored private var bar: NSPanel?

    func open() {
        let previews = PreviewPanel(
            picture: { window in
                try? await Task.sleep(for: window.item.bundleID == "Slow pictures" ? Self.slowPictureDelay : Self.pictureDelay)
                return Self.picture(of: window)
            },
            fullSize: { [weak self] in self?.fullSize(of: $0) },
            choose: { [weak self] in self?.choose($0) },
            close: { [weak self] in self?.close($0) }
        )
        previews.barHeight = Self.bottom + Self.barHeight
        self.previews = previews
        reset()

        let origin = NSScreen.screens.first?.frame.origin ?? .zero
        let frame = NSRect(x: origin.x, y: origin.y + Self.bottom, width: width, height: Self.barHeight)
        let bar = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        bar.level = TaskbarPanel.stackLevel
        bar.isOpaque = false
        bar.backgroundColor = .clear
        bar.hidesOnDeactivate = false
        bar.contentView = NSHostingView(rootView: PlaygroundBar(playground: self))
        bar.orderFrontRegardless()
        self.bar = bar
    }

    func reset() {
        var number: UInt32 = 0
        items = Self.apps.map { app in
            let windows = (1...app.windows).map { index in
                number += 1
                let title = index == 2 ? "A window with a title that is too long for its card" : "\(app.name), window \(index)"
                return TaskbarWindow(id: WindowID(number), item: app.id, title: title, isMinimised: index == 2)
            }
            return TaskbarItem(id: app.id, isPinned: true, windows: windows, activeWindow: app.name == "Three" ? windows[0].id : nil)
        }
        previews?.update(items: items)
    }

    func hovered(_ app: App, _ inside: Bool) {
        guard inside, let item = item(app), !item.windows.isEmpty else { return previews?.pointerLeft() ?? () }
        previews?.pointerEntered(item, name: app.name, above: width * app.place)
    }

    func clicked(_ app: App) {
        guard let item = item(app), !item.windows.isEmpty else { return }
        previews?.show(item, name: app.name, above: width * app.place)
    }

    /// Plays every animation once, for a recording.
    func tour() {
        isSlow = true
        Task {
            func pause(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
            await pause(1)
            for name in ["One", "Three", "Eight", "No pictures", "Slow pictures"] {
                print(name)
                Self.apps.first { $0.name == name }.map(clicked)
                await pause(2)
            }
            Self.apps.first { $0.name == "Three" }.map(clicked)
            await pause(2)
            // As if the pointer were on the last card's close button.
            previews?.isPointerInside = true
            for _ in 0..<3 {
                print("close")
                items.first { $0.id.bundleID == "Three" }?.windows.last.map { close($0.id) }
                await pause(2)
            }
            NSApp.terminate(nil)
        }
    }

    private func item(_ app: App) -> TaskbarItem? { items.first { $0.id == app.id } }

    private func close(_ id: WindowID) {
        Task {
            try? await Task.sleep(for: Self.closingDelay)
            items = items.map { item in
                TaskbarItem(id: item.id, isPinned: true, windows: item.windows.filter { $0.id != id }, activeWindow: item.activeWindow)
            }
            previews?.update(items: items)
        }
    }

    /// The chosen window becomes the active one, and is no longer minimised.
    private func choose(_ id: WindowID) {
        previews?.hide()
        items = items.map { item in
            let windows = item.windows.map {
                TaskbarWindow(id: $0.id, item: $0.item, title: $0.title, isMinimised: $0.isMinimised && $0.id != id)
            }
            return TaskbarItem(id: item.id, isPinned: true, windows: windows, activeWindow: windows.contains { $0.id == id } ? id : nil)
        }
    }

    private func fullSize(of id: WindowID) -> PeekPanel.Shot? {
        guard let window = items.flatMap(\.windows).first(where: { $0.id == id }), let picture = Self.picture(of: window) else { return nil }
        let offset = CGFloat(id.number % 4) * 60
        return (picture, CGRect(x: 160 + offset, y: 80 + offset / 2, width: 900, height: 565))
    }

    private static func picture(of window: TaskbarWindow) -> CGImage? {
        guard let app = apps.first(where: { $0.id == window.item }), app.hasPictures else { return nil }
        let size = NSSize(width: 376, height: 236)
        let image = NSImage(size: size, flipped: false) { rect in
            app.color.setFill()
            rect.fill()
            NSColor.white.withAlphaComponent(0.85).setFill()
            NSBezierPath(rect: NSRect(x: 24, y: 24, width: 200, height: 150)).fill()
            ("\(window.id.number)" as NSString).draw(
                at: NSPoint(x: 270, y: 90), withAttributes: [.font: NSFont.boldSystemFont(ofSize: 56), .foregroundColor: NSColor.white]
            )
            return true
        }
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}

private struct PlaygroundBar: View {
    @Bindable var playground: Playground

    var body: some View {
        ZStack {
            ForEach(Playground.apps) { app in
                Button { playground.clicked(app) } label: {
                    Image(systemName: app.symbol).font(.system(size: 26)).foregroundStyle(Color(nsColor: app.color))
                        .frame(width: 56, height: 56).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHoverAlways { playground.hovered(app, $0) }
                .accessibilityLabel(app.name)
                .position(x: playground.width * app.place, y: 32)
            }
            HStack {
                Toggle("Slow motion", isOn: $playground.isSlow).toggleStyle(.switch)
                Button("Bring windows back") { playground.reset() }
                Button("Quit playground") { NSApp.terminate(nil) }
            }
            .fixedSize()
            .position(x: playground.width * 0.76, y: 32)
        }
        .frame(width: playground.width, height: 64)
        .background(.regularMaterial)
    }
}
