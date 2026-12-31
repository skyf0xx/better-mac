import DeskCore
import Foundation
import Testing

struct ReleaseTests {
    private func json(_ link: String, assets: String = "") -> Data {
        Data(#"{"tag_name":"v1.21","html_url":"\#(link)","assets":[\#(assets)]}"#.utf8)
    }

    private let page = "https://github.com/skyf0xx/better-mac/releases/tag/v1.21"

    @Test func readsTheVersionAndTheDiskImage() throws {
        let image = "https://github.com/skyf0xx/better-mac/releases/download/v1.21/Better-Mac.dmg"
        let release = try Release(json: json(page, assets: #"{"browser_download_url":"\#(image)"}"#))
        #expect(release == Release(version: "1.21", download: URL(string: image)!))
        #expect(try Release(json: json(page)).download.absoluteString == page)
    }

    @Test func refusesLinksToOtherSites() {
        #expect(throws: (any Error).self) { try Release(json: json("https://example.com/Better-Mac.dmg")) }
    }

    @Test func comparesVersionsByNumber() {
        let release = Release(version: "1.20", download: URL(string: page)!)
        #expect(release.isNewer(than: "1.9"))
        #expect(release.isNewer(than: "1.19.5"))
        #expect(!release.isNewer(than: "1.20"))
        #expect(!release.isNewer(than: "1.20.0"))
        #expect(!release.isNewer(than: "2.0"))
    }
}
