import AppKit
import SwiftUI

/// The address bar as text. Takes the keyboard and selects everything as soon as it appears.
struct AddressField: NSViewRepresentable {
    let text: String
    let submit: (String) -> Void
    let cancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSTextField {
        let field = Field(string: text)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 13)
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Address")
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.submit = submit
        context.coordinator.cancel = cancel
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var submit: (String) -> Void = { _ in }
        var cancel: () -> Void = {}
        /// Submitting removes the field, which also ends its editing.
        private var isDone = false

        func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.insertNewline(_:)): finish { submit(textView.string) }
            case #selector(NSResponder.cancelOperation(_:)): finish(cancel)
            default: return false
            }
            return true
        }

        func controlTextDidEndEditing(_ notification: Notification) { finish(cancel) }

        private func finish(_ action: () -> Void) {
            guard !isDone else { return }
            isDone = true
            action()
        }
    }

    private final class Field: NSTextField {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // The window refuses a new first responder while it is still placing the view.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window else { return }
                window.makeFirstResponder(self)
                currentEditor()?.selectAll(nil)
            }
        }
    }
}
