import AppKit
import DeskCore
import DeskSystem
import SwiftUI

/// The progress of one copy or move. An ordinary window, so Explorer stays open until the work is done.
@MainActor
final class TransferWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let control: TransferControl
    private var appearance: Task<Void, any Error>?

    init(title: String, control: TransferControl) {
        self.control = control
        window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        super.init()
        window.isReleasedWhenClosed = false
        window.title = title
        // The same words are in the window itself.
        window.titleVisibility = .hidden
        window.delegate = self
        window.contentView = NSHostingView(rootView: TransferView(title: title, control: control, started: Date()))
    }

    var isVisible: Bool { window.isVisible }

    func show(beside parent: NSWindow?, after delay: Duration) {
        appearance = Task { [weak self] in
            try await Task.sleep(for: delay)
            self?.show(beside: parent)
        }
    }

    /// Stays hidden while the user answers a question.
    func holdBack() { appearance?.cancel() }

    func show(beside parent: NSWindow?) {
        guard !window.isVisible else { return }
        window.layoutIfNeeded()
        let size = window.frame.size
        if let frame = parent?.frame {
            window.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
        } else {
            window.center()
        }
        window.orderFront(nil)
    }

    func close() {
        holdBack()
        if window.isVisible || window.isMiniaturized { window.close() }
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        control.cancel()
        return false
    }
}

private struct TransferView: View {
    private static let refresh: TimeInterval = 0.2
    let title: String
    let control: TransferControl
    let started: Date

    var body: some View {
        TimelineView(.periodic(from: started, by: Self.refresh)) { time in
            let state = control.state
            let progress = TransferProgress(done: state.done, total: state.total, elapsed: time.date.timeIntervalSince(started))
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                Text(heading(state, progress)).font(.system(size: 17)).monospacedDigit()
                if state.isRunning, state.total > 0 { ProgressView(value: progress.share) } else { ProgressView().progressViewStyle(.linear) }
                Group {
                    Text("Name: \(state.current)").lineLimit(1).truncationMode(.middle)
                    Text(state.total > 0 ? "Time remaining: \(progress.remainingText)" : "Time remaining: Calculating…")
                }
                .font(.system(size: 12))
                HStack {
                    Spacer()
                    Button("Cancel") { control.cancel() }.keyboardShortcut(.cancelAction).disabled(state.isCancelled)
                }
            }
        }
        .padding(18)
        .frame(width: 430)
    }

    private func heading(_ state: TransferControl.State, _ progress: TransferProgress) -> String {
        if state.isCancelled { return "Cancelling…" }
        return state.isRunning && state.total > 0 ? "\(Int(progress.share * 100))% complete" : "Preparing…"
    }
}
