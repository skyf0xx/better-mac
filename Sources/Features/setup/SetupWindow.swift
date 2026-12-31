import AppKit
import DeskRuntime
import SwiftUI

/// What the setup window shows. macOS sends no notification for a granted permission, so it asks every second.
@MainActor
@Observable
final class SetupModel {
    var granted: Set<Permission> = []
    var wasConfigured = false
    var problems: [String] = []
    var askedForFolders = false

    /// Comes after the others, because macOS reopens the app for it.
    var offersScreenRecording: Bool {
        granted.contains(.screenRecording) || (granted.contains(.accessibility) && (askedForFolders || !wasConfigured))
    }

    func refresh() { granted = Set(Permission.allCases.filter(\.isGranted)) }
}

@MainActor
final class SetupWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let model: SetupModel
    var onClose: () -> Void = {}
    private var timer: Timer?

    init(model: SetupModel) {
        self.model = model
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        super.init()
        window.title = Product.name
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentViewController = NSHostingController(rootView: SetupView(model: model) { [weak self] in self?.window.close() })
    }

    func show() {
        model.refresh()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [model] _ in MainActor.assumeIsolated { model.refresh() } }
        window.present()
    }

    func close() { window.close() }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
        onClose()
    }
}

extension NSWindow {
    /// Opens in the middle of the screen, or comes to the front when already open.
    func present() {
        if !isVisible {
            // The window has no size to centre before its content is laid out.
            if let contentView { setContentSize(contentView.fittingSize) }
            center()
        }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
        // macOS may refuse to activate an app that has no Dock icon.
        orderFrontRegardless()
    }
}

private struct SetupView: View {
    let model: SetupModel
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set up \(Product.name)").font(.title2.bold())
                Text("\(Product.name) needs a few permissions from macOS. You can change them later in System Settings.")
                    .foregroundStyle(.secondary)
            }
            if model.wasConfigured { configured }
            Divider()
            SetupRow(
                title: "Accessibility", isDone: model.granted.contains(.accessibility), button: "Allow…",
                detail: "Needed for the taskbar, window snapping, ⌘Tab, and cutting and pasting files."
            ) { ask(.accessibility) }
            SetupRow(
                title: "Your folders", isDone: model.askedForFolders, button: "Open Explorer",
                detail: "Lets Explorer show your Desktop, Documents and Downloads."
            ) {
                model.askedForFolders = true
                SetupActions.openExplorer()
            }
            SetupRow(
                title: "Full Disk Access (optional)", isDone: model.granted.contains(.fullDiskAccess), button: "Allow…",
                detail: "Lets Explorer open the Recycle Bin and other protected folders."
            ) { ask(.fullDiskAccess) }
            if model.offersScreenRecording {
                SetupRow(
                    title: "Screen Recording", isDone: model.granted.contains(.screenRecording), button: "Allow…",
                    detail: "Shows window previews on the taskbar and in ⌘Tab."
                ) { ask(.screenRecording) }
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

    @ViewBuilder private var configured: some View {
        if model.problems.isEmpty {
            Label("\(Product.name) is installed and will start when you next log in.", systemImage: "checkmark.circle.fill")
                .symbolRenderingMode(.multicolor)
        } else {
            ForEach(model.problems, id: \.self) { problem in
                Label(problem, systemImage: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
            }
        }
    }

    /// The system prompt appears only the first time, so System Settings opens as well.
    private func ask(_ permission: Permission) {
        permission.request()
        permission.openSettings()
    }
}

private struct SetupRow: View {
    let title: String
    let isDone: Bool
    let button: String
    let detail: String
    let action: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isDone ? Color.green : Color.secondary)
                .accessibilityLabel(isDone ? "Done" : "Not done")
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail).foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            if !isDone { Button(button, action: action) }
        }
    }
}
