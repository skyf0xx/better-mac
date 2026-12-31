import AppKit
import DeskRuntime
import SwiftUI

/// Lists what the app adds to the Mac.
@MainActor
final class FeaturesWindow {
    private let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)

    init() {
        window.title = "Features"
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: FeaturesView { [weak self] in self?.close() })
    }

    func show() { window.present() }
    func close() { window.close() }
}

private struct FeaturesView: View {
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(Product.name).font(.title.bold())
            FeatureGroup("Windows") {
                FeatureRow("Maximises a window instead of going full screen") { WindowButton("Green button", color: .green) }
                FeatureRow("Quits an app when you close its last window") { WindowButton("Red button", color: .red) }
                FeatureRow("Drag a window to an edge or corner to snap it into place") { Symbol("rectangle.lefthalf.filled") }
                FeatureRow("Improved window switching") { KeyCaps("⌘", "Tab") }
            }
            FeatureGroup("Shortcuts") {
                FeatureRow("Double tap the title bar or menu bar to maximise a window") { Symbol("cursorarrow.click.2") }
                FeatureRow("Cut a file") { KeyCaps("⌘", "X") }
                FeatureRow("Paste it somewhere else") { KeyCaps("⌘", "V") }
            }
            FeatureGroup("Files") {
                FeatureRow("An enhanced Mac Explorer to manage your files") { Symbol("folder") }
            }
            FeatureGroup("Dock") {
                FeatureRow("An enhanced Mac Dock to manage your apps") { Symbol("dock.rectangle") }
                FeatureRow("Click an app’s icon to minimise its window, and again to bring it back") { Symbol("macwindow") }
            }
            HStack {
                Spacer()
                Button("Done", action: done).keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 520)
    }
}

private struct FeatureGroup<Rows: View>: View {
    let title: String
    let rows: Rows

    init(_ title: String, @ViewBuilder rows: () -> Rows) {
        self.title = title
        self.rows = rows()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            rows
        }
    }
}

private struct FeatureRow<Mark: View>: View {
    private static var markWidth: CGFloat { 76 }

    let text: String
    let mark: Mark

    init(_ text: String, @ViewBuilder mark: () -> Mark) {
        self.text = text
        self.mark = mark()
    }

    var body: some View {
        HStack(spacing: 12) {
            mark.frame(width: Self.markWidth, alignment: .leading)
            Text(text)
        }
        .frame(minHeight: 24)
        .accessibilityElement(children: .combine)
    }
}

private struct WindowButton: View {
    let name: String
    let color: Color

    init(_ name: String, color: Color) {
        self.name = name
        self.color = color
    }

    var body: some View {
        Circle().fill(color.gradient).frame(width: 14, height: 14).accessibilityElement().accessibilityLabel(name)
    }
}

private struct Symbol: View {
    let name: String

    init(_ name: String) { self.name = name }

    var body: some View {
        Image(systemName: name).font(.title3).foregroundStyle(.secondary).accessibilityHidden(true)
    }
}

private struct KeyCaps: View {
    let keys: [String]

    init(_ keys: String...) { self.keys = keys }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(keys, id: \.self) { key in
                Text(key)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 7)
                    .frame(minWidth: 24, minHeight: 24)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 6))
            }
        }
    }
}
