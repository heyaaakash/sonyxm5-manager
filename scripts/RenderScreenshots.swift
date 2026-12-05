import AppKit
import SwiftUI

_ = NSApplication.shared
NSApp.setActivationPolicy(.prohibited)
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let window = NSWindow(contentRect: CGRect(origin: .zero, size: HeadphonePanel.size),
                      styleMask: [.borderless], backing: .buffered, defer: false)
let model = BluetoothManager(demo: true)
model.start()
let draft = PanelDraft()

func render(_ name: String, section: PanelSection, dark: Bool, model: BluetoothManager) throws {
    draft.section = section
    let content = HeadphonePanel(model: model, draft: draft)
        .environment(\.colorScheme, dark ? .dark : .light)
    let view = NSHostingView(rootView: content)
    view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    window.appearance = view.appearance
    view.frame = CGRect(origin: .zero, size: HeadphonePanel.size)
    window.contentView = view
    view.layoutSubtreeIfNeeded()
    RunLoop.current.run(until: Date().addingTimeInterval(0.13))
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { fatalError("Missing bitmap") }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    let file = root.appendingPathComponent(name + ".png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: file)
    print(file.path)
}

try render("listen-light", section: .listen, dark: false, model: model)
try render("listen-dark", section: .listen, dark: true, model: model)
try render("sound-dark", section: .sound, dark: true, model: model)
try render("device-light", section: .device, dark: false, model: model)
if let noise = model.state.noise {
    model.change(.noise(NoiseControl(mode: .ambient, level: noise.level, focus: noise.focus)))
}
try render("ambient-light", section: .listen, dark: false, model: model)
try render("disconnected-dark", section: .listen, dark: true, model: BluetoothManager(demo: true))
