import AppKit
import DeskCore
import DeskSystem
import UniformTypeIdentifiers

/// Yellow folders and coloured icons for the standard places, drawn in code.
@MainActor
enum ExplorerIcons {
    private static var cache: [String: NSImage] = [:]
    private static let standard: [String: (symbol: String, colour: NSColor)] = [
        URL.desktopDirectory.path: ("menubar.dock.rectangle", .systemBlue),
        URL.downloadsDirectory.path: ("arrow.down.to.line.compact", .systemTeal),
        URL.documentsDirectory.path: ("doc.text.fill", .systemGray),
        URL.picturesDirectory.path: ("photo.fill", .systemCyan),
        URL.musicDirectory.path: ("music.note", .systemOrange),
        URL.moviesDirectory.path: ("film.fill", .systemPurple),
    ]

    static func icon(for location: ExplorerLocation, side: CGFloat) -> NSImage {
        switch location {
        case .home: symbol("house.fill", .systemOrange, side)
        case .thisMac: symbol("display", .systemBlue, side)
        case .folder(let folder): icon(forFolder: folder, side: side)
        case .archive(let archive, let inside): inside.isEmpty ? file(archive, side: side) : yellowFolder(side)
        }
    }

    static func drive(side: CGFloat) -> NSImage { symbol("internaldrive.fill", .systemGray, side) }

    static func icon(for item: FolderItem, side: CGFloat) -> NSImage {
        guard !item.isFolder else { return icon(forFolder: item.url, side: side) }
        return file(item.url, side: side)
    }

    static func file(_ url: URL, side: CGFloat) -> NSImage {
        // Files inside archives are not on disk, so only their name says what they are.
        let icon = FileManager.default.fileExists(atPath: url.path) ? NSWorkspace.shared.icon(forFile: url.path)
            : NSWorkspace.shared.icon(for: UTType(filenameExtension: url.pathExtension) ?? .data)
        icon.size = NSSize(width: side, height: side)
        return icon
    }

    private static func icon(forFolder folder: URL, side: CGFloat) -> NSImage {
        if RecycleBin.isBin(folder) { return symbol("trash.fill", .systemGray, side) }
        if let place = standard[folder.path] { return symbol(place.symbol, place.colour, side) }
        let parent = folder.deletingLastPathComponent().path
        return folder.path == "/" || parent == "/Volumes" ? drive(side: side) : yellowFolder(side)
    }

    private static func symbol(_ name: String, _ colour: NSColor, _ side: CGFloat) -> NSImage {
        cached("\(name)|\(side)") {
            let style = NSImage.SymbolConfiguration(pointSize: side * 0.72, weight: .medium)
                .applying(NSImage.SymbolConfiguration(paletteColors: [colour]))
            let glyph = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(style) ?? NSImage()
            return NSImage(size: NSSize(width: side, height: side), flipped: false) { area in
                let scale = min(1, area.width / glyph.size.width, area.height / glyph.size.height)
                let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
                glyph.draw(in: NSRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height))
                return true
            }
        }
    }

    private static func yellowFolder(_ side: CGFloat) -> NSImage {
        cached("folder|\(side)") {
            NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
                func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> NSRect {
                    NSRect(x: x * side, y: y * side, width: width * side, height: height * side)
                }
                let corner = side * 0.05
                NSColor(red: 0.90, green: 0.62, blue: 0.16, alpha: 1).setFill()
                NSBezierPath(roundedRect: rect(0.05, 0.60, 0.40, 0.25), xRadius: corner, yRadius: corner).fill()
                NSBezierPath(roundedRect: rect(0.05, 0.16, 0.90, 0.60), xRadius: corner, yRadius: corner).fill()
                let front = NSBezierPath(roundedRect: rect(0.05, 0.14, 0.90, 0.53), xRadius: corner, yRadius: corner)
                NSGradient(
                    starting: NSColor(red: 1.0, green: 0.87, blue: 0.48, alpha: 1), ending: NSColor(red: 0.98, green: 0.76, blue: 0.24, alpha: 1)
                )?.draw(in: front, angle: -90)
                return true
            }
        }
    }

    private static func cached(_ key: String, make: () -> NSImage) -> NSImage {
        if let known = cache[key] { return known }
        let made = make()
        cache[key] = made
        return made
    }
}
