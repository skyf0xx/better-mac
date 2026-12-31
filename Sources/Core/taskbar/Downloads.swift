import Foundation

/// One item in the Downloads folder.
public struct Download: Equatable, Sendable, Identifiable {
    public let url: URL
    public let name: String
    /// When it arrived in the folder, which can be long after it was last edited.
    public let added: Date

    public init(url: URL, name: String, added: Date) {
        self.url = url
        self.name = name
        self.added = added
    }

    public var id: URL { url }
}

/// Which downloads the taskbar lists.
public enum Downloads {
    public static let limit = 5

    /// The names browsers give to downloads that are still arriving.
    private static let unfinished: Set<String> = ["download", "crdownload", "opdownload", "part", "partial"]

    /// The newest finished downloads, newest first.
    public static func recent(_ all: [Download], limit: Int = limit) -> [Download] {
        let names = Set(all.map(\.url.lastPathComponent))
        let finished = all.filter { item in
            let file = item.url.lastPathComponent
            // Firefox also puts an empty file under the final name while its ".part" file grows.
            return !file.hasPrefix(".") && !unfinished.contains(item.url.pathExtension.lowercased()) && !names.contains(file + ".part")
        }
        return Array(finished.sorted { ($0.added, $1.name) > ($1.added, $0.name) }.prefix(limit))
    }

    /// How long ago a download arrived, such as "2 min ago", "Yesterday", "Monday" or "28 Dec".
    public static func age(of added: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: added), to: calendar.startOfDay(for: now)).day ?? 0
        if days <= 0 {
            let minutes = max(0, Int(now.timeIntervalSince(added) / 60))
            if minutes < 1 { return "Just now" }
            return minutes < 60 ? "\(minutes) min ago" : "\(minutes / 60) hr ago"
        }
        if days == 1 { return "Yesterday" }
        var style = Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone)
        if days < 7 {
            style = style.weekday(.wide)
        } else {
            style = style.day().month(.abbreviated)
            if !calendar.isDate(added, equalTo: now, toGranularity: .year) { style = style.year() }
        }
        return added.formatted(style)
    }
}
