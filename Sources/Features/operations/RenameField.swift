import AppKit

/// Edits a name in place, on top of the label that shows it.
@MainActor
final class RenameField: NSTextField, NSTextFieldDelegate {
    private let stemLength: Int
    private var done: ((String?) -> Void)?

    /// - Parameter done: called once, with nil when the user gives up.
    init(name: String, stem: String, done: @escaping (String?) -> Void) {
        stemLength = (stem as NSString).length
        self.done = done
        super.init(frame: .zero)
        stringValue = name
        delegate = self
        font = .systemFont(ofSize: NSFont.systemFontSize)
        usesSingleLineMode = true
        cell?.isScrollable = true
        focusRingType = .none
        isBordered = false
        drawsBackground = true
        backgroundColor = ExplorerTheme.field
        wantsLayer = true
        layer?.borderWidth = 1
        setAccessibilityLabel("Name")
        translatesAutoresizingMaskIntoConstraints = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("RenameField is created in code") }

    /// Covers the label and takes the keyboard, with everything but the extension selected.
    func cover(_ label: NSTextField, in cell: NSView) {
        alignment = label.alignment
        font = label.font
        cell.addSubview(self)
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: label.leadingAnchor, constant: -2),
            trailingAnchor.constraint(equalTo: label.trailingAnchor, constant: 2),
            topAnchor.constraint(equalTo: label.topAnchor, constant: -2),
        ])
        effectiveAppearance.performAsCurrentDrawingAppearance { layer?.borderColor = ExplorerTheme.accent.cgColor }
        cell.layoutSubtreeIfNeeded()
        window?.makeFirstResponder(self)
        currentEditor()?.selectedRange = NSRange(location: 0, length: stemLength)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.insertNewline(_:)): finish(textView.string)
        case #selector(NSResponder.cancelOperation(_:)): finish(nil)
        default: return false
        }
        return true
    }

    /// Clicking elsewhere keeps the new name, as in Windows.
    func controlTextDidEndEditing(_ notification: Notification) { finish(stringValue) }

    private func finish(_ name: String?) {
        guard let done else { return }
        self.done = nil
        removeFromSuperview()
        done(name)
    }
}
