import DeskCore
import Foundation
import Testing

struct DownloadsTests {
    private func item(_ name: String, _ seconds: TimeInterval) -> Download {
        Download(url: URL(filePath: "/downloads/\(name)"), name: name, added: Date(timeIntervalSince1970: seconds))
    }

    @Test func listsTheNewestFiveFirst() {
        let all = (1...8).map { item("file\($0).pdf", TimeInterval($0)) }
        #expect(Downloads.recent(all).map(\.name) == ["file8.pdf", "file7.pdf", "file6.pdf", "file5.pdf", "file4.pdf"])
    }

    @Test func leavesOutHiddenAndUnfinishedDownloads() {
        let all = [
            item(".DS_Store", 9), item("a.zip.crdownload", 8), item("b.dmg.download", 7), item("c.iso", 6),
            item("c.iso.part", 5), item("done.pdf", 1),
        ]
        #expect(Downloads.recent(all).map(\.name) == ["done.pdf"])
    }

    @Test func saysHowLongAgo() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "en_GB")
        // Friday, 1 January 2027, 12:00 UTC.
        let now = Date(timeIntervalSince1970: 1_798_804_800)
        func age(_ seconds: TimeInterval) -> String { Downloads.age(of: now - seconds, now: now, calendar: calendar) }
        #expect(age(20) == "Just now")
        #expect(age(120) == "2 min ago")
        #expect(age(3 * 3600) == "3 hr ago")
        #expect(age(86_400) == "Yesterday")
        #expect(age(4 * 86_400) == "Monday")
        #expect(age(10 * 86_400) == "22 Dec 2026")
    }
}
