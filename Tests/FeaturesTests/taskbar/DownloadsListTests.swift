import AppKit
import DeskCore
import Foundation
import Testing
@testable import DeskFeatures

@MainActor
struct DownloadsListTests {
    private struct Refused: Error {}

    @Test func saysWhyThereIsNothingToList() {
        let model = DownloadsModel()
        model.fill(.success([]))
        #expect(model.message == "No downloads yet")
        model.fill(.failure(Refused()))
        #expect(model.message?.hasPrefix("Downloads cannot be read.") == true)
    }

    @Test func theButtonRowStopsBeforeDownloadsAndTheBin() {
        let model = TaskbarModel()
        model.width = 1000
        var list = TaskbarList(pins: (0..<40).map { TaskbarItemID(bundleID: "app\($0)") })
        list.update(windows: [], activeWindow: nil)
        model.buttons = list.items.map { TaskbarButton(item: $0, name: "", icon: NSImage()) }
        let end = model.row.left(of: 39) + model.row.buttonWidth
        #expect(end <= 1000 - 2 * model.size.buttonSize.width - TaskbarModel.endMargin)
    }
}
