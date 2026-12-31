public enum ArchiveProblem: Error, Equatable, Sendable {
    case locked
    case damaged
    case readOnlyFolder
    case cancelled
    case failed(String)

    public var reason: String {
        switch self {
        case .locked: "It is password-protected, which Explorer can’t open."
        case .damaged: "It is damaged or incomplete, or not a real archive."
        case .readOnlyFolder: "You can’t add files to the folder it is in. Copy it somewhere else first."
        case .cancelled: "Cancelled."
        case .failed(let reason): reason
        }
    }
}
