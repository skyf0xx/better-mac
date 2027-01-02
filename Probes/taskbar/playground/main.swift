import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let playground = Playground()
playground.open()
if UserDefaults.standard.bool(forKey: "tour") { playground.tour() }
app.run()
