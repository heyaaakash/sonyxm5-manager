import AppKit
import Combine
import SwiftUI

@main
enum SonyXM5Manager {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        switch arguments {
        case ["--help"]:
            print("SonyXM5Manager [--demo | --demo-probe | --paired | --probe | --verify-controls | --demo-verify]\n               [--verify-new-controls | --demo-verify-new | --verify-touch-lock | --verify-multipoint | --verify-volume | --verify-voice-guidance | --verify-connection-priority | --verify-playback | --touch-panel on|off | --multipoint on|off | --help]")
        case ["--paired"]:
            for device in BluetoothManager.paired() {
                print("\(device.nameOrAddress ?? "WH-1000XM5")\t\(device.isConnected() ? "connected" : "disconnected")")
            }
        case ["--probe"], ["--demo-probe"], ["--verify-controls"], ["--demo-verify"]:
            let demo = arguments[0].hasPrefix("--demo-")
            let verify = arguments == ["--verify-controls"] || arguments == ["--demo-verify"]
            exit(runProbe(demo: demo, verify: verify))
        case ["--verify-new-controls"], ["--demo-verify-new"]:
            exit(runProbe(demo: arguments == ["--demo-verify-new"], added: ControlCheck.AddedControl.allCases))
        case ["--verify-touch-lock"]:
            exit(runProbe(demo: false, added: [.touchLock]))
        case ["--verify-multipoint"]:
            exit(runProbe(demo: false, added: [.multipoint]))
        case ["--verify-volume"]:
            exit(runProbe(demo: false, added: [.volume]))
        case ["--verify-voice-guidance"]:
            exit(runProbe(demo: false, added: [.voiceGuidance]))
        case ["--verify-connection-priority"]:
            exit(runProbe(demo: false, added: [.connectionPriority]))
        case ["--verify-playback"]:
            exit(runProbe(demo: false, added: [.playback]))
        case ["--touch-panel", "on"], ["--touch-panel", "off"]:
            exit(runProbe(demo: false, requested: .touchPanel(arguments[1] == "on")))
        case ["--multipoint", "on"], ["--multipoint", "off"]:
            exit(runProbe(demo: false, requested: .multipoint(arguments[1] == "on")))
        case [], ["--demo"]:
            let app = NSApplication.shared
            let delegate = AppDelegate(demo: arguments == ["--demo"])
            app.delegate = delegate
            app.setActivationPolicy(.accessory)
            withExtendedLifetime(delegate) { app.run() }
        default:
            fputs("Unknown arguments. Use --help.\n", stderr)
            exit(64)
        }
    }

    private static func runProbe(demo: Bool, verify: Bool = false,
                                 added: [ControlCheck.AddedControl] = [], requested: Change? = nil) -> Int32 {
        if !demo, !BluetoothManager.paired().contains(where: { $0.isConnected() }) {
            fputs("No paired, connected WH-1000XM5 is visible to macOS.\n", stderr)
            return 2
        }
        let manager = BluetoothManager(demo: demo)
        manager.start()
        let expiry = Date().addingTimeInterval(22)
        var settled: Date?
        while Date() < expiry {
            if manager.ready && !manager.busy {
                if settled == nil { settled = Date().addingTimeInterval(0.75) }
                if let settled, Date() >= settled { break }
            } else {
                settled = nil
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        defer { manager.stop() }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let checks: [ControlCheck.Result]?
        if manager.ready, verify { checks = ControlCheck.run(manager) }
        else if manager.ready, !added.isEmpty { checks = ControlCheck.run(added, on: manager) }
        else { checks = nil }
        let confirmed = requested.map { ControlCheck.apply($0, to: manager) }
        let result = ProbeResult(simulated: demo, status: manager.status, ready: manager.ready,
                                 rejectedFrames: manager.rejectedFrames, settings: manager.state,
                                 connectedAudioHosts: manager.state.hosts?.count,
                                 activeAudioSource: manager.state.hosts?.contains(where: \.playing),
                                 sourceSwitchSupported: manager.state.sourceSwitchSupported, controlChecks: checks,
                                 requestedControlConfirmed: confirmed)
        if let data = try? encoder.encode(result) { print(String(decoding: data, as: UTF8.self)) }
        guard manager.ready, manager.state.battery != nil, manager.state.noise != nil else { return 3 }
        if confirmed == false { return 4 }
        if verify || !added.isEmpty {
            guard let checks, checks.count == (verify ? 3 : added.count),
                  checks.allSatisfy({ $0.changeConfirmed && $0.originalRestored }) else { return 4 }
        }
        return 0
    }

    private struct ProbeResult: Encodable {
        let simulated: Bool
        let status: String
        let ready: Bool
        let rejectedFrames: Int
        let settings: DeviceState
        let connectedAudioHosts: Int?
        let activeAudioSource: Bool?
        let sourceSwitchSupported: Bool
        let controlChecks: [ControlCheck.Result]?
        let requestedControlConfirmed: Bool?
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private let model: BluetoothManager
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let draft = PanelDraft()
    private var observation: AnyCancellable?
    private var localClickMonitor: Any?
    private var globalClickMonitor: Any?

    init(demo: Bool) {
        model = BluetoothManager(demo: demo)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        popover.behavior = .transient
        popover.delegate = self
        popover.contentSize = HeadphonePanel.size
        popover.contentViewController = NSHostingController(rootView: HeadphonePanel(model: model, draft: draft))
        if let button = item.button {
            button.target = self
            button.action = #selector(togglePanel)
            button.image = NSImage(systemSymbolName: "headphones", accessibilityDescription: "Sony XM5 Manager")
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
            observation = model.$state.sink { [weak button] state in
                button?.title = state.battery.map { " \($0.level)%" } ?? ""
                button?.toolTip = state.battery.map { "Sony XM5 Manager · \($0.level)% battery" } ?? "Sony XM5 Manager"
            }
        }
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopClickMonitoring()
        model.stop()
    }

    func popoverDidClose(_ notification: Notification) {
        stopClickMonitoring()
    }

    @objc private func togglePanel() {
        guard let button = item.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            if popover.isShown { startClickMonitoring() }
        }
    }

    private func startClickMonitoring() {
        stopClickMonitoring()
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.popover.performClose(nil)
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            self?.dismissForLocalClick(event)
            return event
        }
    }

    private func dismissForLocalClick(_ event: NSEvent) {
        guard popover.isShown else { return }
        if let popoverWindow = popover.contentViewController?.view.window {
            var window = event.window
            while let current = window {
                if current === popoverWindow { return }
                window = current.parent ?? current.sheetParent
            }
        }
        if event.type == .leftMouseDown, let button = item.button,
           let window = button.window, event.window === window,
           button.convert(button.bounds, to: nil).contains(event.locationInWindow) {
            return // The status item handles its own toggle.
        }
        popover.performClose(nil)
    }

    private func stopClickMonitoring() {
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
        localClickMonitor = nil
        globalClickMonitor = nil
    }
}
