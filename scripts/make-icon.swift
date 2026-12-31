// Usage: swift scripts/make-icon.swift <explorer|shell> <output.icns>. Draws an app icon.
import AppKit

let isExplorer = CommandLine.arguments[1] == "explorer"
let output = CommandLine.arguments[2]
let set = FileManager.default.temporaryDirectory.appending(path: "Explorer-\(ProcessInfo.processInfo.processIdentifier).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: set) }

func draw(_ pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let side = CGFloat(pixels), tile = NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * 0.1, dy: side * 0.1)
    let shape = NSBezierPath(roundedRect: tile, xRadius: side * 0.18, yRadius: side * 0.18)
    NSGradient(starting: NSColor(red: 0.16, green: 0.55, blue: 0.96, alpha: 1), ending: NSColor(red: 0.08, green: 0.33, blue: 0.78, alpha: 1))!
        .draw(in: shape, angle: -90)
    let style = NSImage.SymbolConfiguration(pointSize: side * 0.4, weight: .medium).applying(.init(paletteColors: [isExplorer ? NSColor(red: 1, green: 0.84, blue: 0.36, alpha: 1) : .white]))
    let folder = NSImage(systemSymbolName: isExplorer ? "folder.fill" : "menubar.dock.rectangle", accessibilityDescription: nil)!.withSymbolConfiguration(style)!
    folder.draw(in: NSRect(x: (side - folder.size.width) / 2, y: (side - folder.size.height) / 2, width: folder.size.width, height: folder.size.height))
    return bitmap.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    try draw(points).write(to: set.appending(path: "icon_\(points)x\(points).png"))
    try draw(points * 2).write(to: set.appending(path: "icon_\(points)x\(points)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(filePath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", output]
try tool.run()
tool.waitUntilExit()
