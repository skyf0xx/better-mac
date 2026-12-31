import Foundation

/// The two apps of this product. Explorer is inside the main one.
@MainActor
enum Product {
    static let name = "Mac Desktop"
    static let mainID = "local.macdesktop.shell"
    static let explorerID = "local.macdesktop.explorer"
    static var app: URL { Bundle.main.bundleURL }
    static var explorer: URL { app.appending(path: "Contents/Applications/Explorer.app", directoryHint: .isDirectory) }
}
