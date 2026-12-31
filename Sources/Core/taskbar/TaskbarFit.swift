import CoreGraphics

public enum TaskbarFit {
    /// A new frame for a window that fills the height of the display and so runs under the taskbar, or nil when it is fine.
    /// Windows the user placed partly under the taskbar are left alone.
    public static func trimmed(_ frame: CGRect, area: CGRect) -> CGRect? {
        let startsAtTop = frame.minY <= area.minY + 2
        guard startsAtTop, frame.maxY > area.maxY, frame.intersects(area) else { return nil }
        return CGRect(x: frame.minX, y: area.minY, width: frame.width, height: area.height)
    }
}
