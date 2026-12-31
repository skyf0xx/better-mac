import Foundation

/// One item an operation could not finish, and why.
public struct OperationFailure: Equatable, Sendable {
    public let name: String
    public let reason: String

    public init(name: String, reason: String) {
        self.name = name
        self.reason = reason
    }
}

/// The wording of dialogs about file operations.
public enum OperationText {
    private static let listed = 5

    public static func items(_ count: Int) -> String { count == 1 ? "1 item" : "\(count.formatted()) items" }

    public static func progress(_ kind: TransferKind, count: Int, folder: String) -> String {
        "\(kind == .copy ? "Copying" : "Moving") \(items(count)) to “\(folder)”"
    }

    public static func clash(names: [String], folder: String) -> String {
        names.count == 1 ? "“\(folder)” already has a file named “\(names[0])”"
            : "“\(folder)” already has \(names.count.formatted()) files with the same names"
    }

    public static func failure(_ verb: String, _ failures: [OperationFailure]) -> (title: String, detail: String) {
        let title = failures.count == 1 ? "“\(failures[0].name)” couldn’t be \(verb)" : "\(items(failures.count)) couldn’t be \(verb)"
        guard failures.count > 1 else { return (title, failures.first?.reason ?? "") }
        var lines = failures.prefix(listed).map { "\($0.name): \($0.reason)" }
        if failures.count > listed { lines.append("And \((failures.count - listed).formatted()) more.") }
        return (title, lines.joined(separator: "\n"))
    }
}
