import AppKit
import DeskCore
import DeskRuntime

/// Offers three sizes and a slider for any size between the smallest and the largest.
@MainActor
final class TaskbarSizeMenu: NSMenu {
    private static let presets: [(name: String, size: TaskbarSize)] = [("Small", .small), ("Medium", .medium), ("Large", .large)]
    private static let sliderFrame = NSRect(x: 0, y: 0, width: 240, height: 34)

    private let choose: (TaskbarSize) -> Void
    private var presetItems: [NSMenuItem] = []

    init(size: TaskbarSize, choose: @escaping (TaskbarSize) -> Void) {
        self.choose = choose
        super.init(title: "")
        addItem(.sectionHeader(title: "Taskbar Size"))
        presetItems = Self.presets.map { preset in ActionMenuItem(preset.name) { choose(preset.size) } }
        presetItems.forEach(addItem)
        addItem(.separator())
        addItem(sliderItem(size))
        check(size)
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("TaskbarSizeMenu is created in code") }

    private func sliderItem(_ size: TaskbarSize) -> NSMenuItem {
        let range = TaskbarSize.iconSizes
        let slider = NSSlider(
            value: size.iconSize, minValue: range.lowerBound, maxValue: range.upperBound, target: self, action: #selector(slid)
        )
        slider.isContinuous = true
        slider.setAccessibilityLabel("Taskbar size")
        slider.frame = Self.sliderFrame.insetBy(dx: 14, dy: 5)
        let view = NSView(frame: Self.sliderFrame)
        view.addSubview(slider)
        let item = NSMenuItem()
        item.view = view
        return item
    }

    @objc private func slid(_ slider: NSSlider) {
        let size = TaskbarSize(iconSize: slider.doubleValue)
        choose(size)
        check(size)
    }

    private func check(_ size: TaskbarSize) {
        for (item, preset) in zip(presetItems, Self.presets) { item.state = preset.size == size ? .on : .off }
    }
}
