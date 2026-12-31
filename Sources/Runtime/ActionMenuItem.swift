import AppKit

/// A menu item that runs a closure.
@MainActor
public final class ActionMenuItem: NSMenuItem {
    private let handler: @MainActor () -> Void

    public init(_ title: String, key: String = "", checked: Bool = false, handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: key)
        target = self
        state = checked ? .on : .off
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("ActionMenuItem is created in code") }

    @objc private func run() { handler() }
}
