import AppKit
import IOBluetooth
import SwiftUI

final class BluetoothManager: NSObject, ObservableObject, IOBluetoothRFCOMMChannelDelegate {
    @Published private(set) var state = DeviceState()
    @Published private(set) var status = "Looking for connected headphones"
    @Published private(set) var ready = false
    @Published private(set) var busy = false
    @Published private(set) var notice: String?
    @Published private(set) var rejectedFrames = 0

    private var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?
    private var notification: IOBluetoothUserNotification?
    private var timer: Timer?
    private var phase = Phase.waiting
    private var deadline: TimeInterval = 0
    private var nextAttempt: TimeInterval = 0
    private var nextRefresh: TimeInterval = 0
    private var session = MDRSession()
    private var running = false
    private let demo: Bool
    private var demoSequence: UInt8 = 0
    private var demoValues = DemoValues()

    private enum Phase { case waiting, discovering, opening, active }
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private static let service: IOBluetoothSDPUUID = {
        var bytes = XM5.service.uuid
        return withUnsafeBytes(of: &bytes) { IOBluetoothSDPUUID(bytes: $0.baseAddress, length: 16) }
    }()

    init(demo: Bool = false) {
        self.demo = demo
        super.init()
    }

    static func paired() -> [IOBluetoothDevice] {
        ((IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []).filter {
            XM5.recognizes($0.nameOrAddress ?? "")
        }
    }

    func start() {
        guard !running else { return }
        running = true
        if demo {
            phase = .active
            transmit(session.start(at: now))
            publish()
            return
        }
        notification = IOBluetoothDevice.register(forConnectNotifications: self, selector: #selector(connected(_:device:)))
        let timer = Timer(timeInterval: 0.25, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        tick()
    }

    func stop() {
        running = false
        timer?.invalidate()
        timer = nil
        notification?.unregister()
        notification = nil
        reset("Stopped", delay: 0)
    }

    func attach() {
        guard !demo, phase == .waiting else { return }
        nextAttempt = 0
        tick()
    }

    func change(_ value: Change) {
        transmit(session.set(value, at: now))
        publish()
    }

    func skip(_ direction: TrackDirection) {
        transmit(session.skip(direction, at: now))
        publish()
    }

    func refresh() {
        transmit(session.refresh(at: now, all: true))
        publish()
    }

    @objc private func connected(_ notification: IOBluetoothUserNotification, device: IOBluetoothDevice) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.running, self.phase == .waiting, XM5.recognizes(device.nameOrAddress ?? "") else { return }
            self.nextAttempt = self.now + 1
        }
    }

    @objc private func tick() {
        switch phase {
        case .waiting:
            guard now >= nextAttempt else { return }
            nextAttempt = now + 4
            guard let candidate = Self.paired().first(where: { $0.isConnected() }) else {
                status = "Connect WH-1000XM5 in macOS Bluetooth settings"
                return
            }
            device = candidate
            status = "Finding Sony control service…"
            if let id = channelID(candidate) { open(candidate, channelID: id) }
            else {
                phase = .discovering
                deadline = now + 8
                guard candidate.isConnected(),
                      candidate.performSDPQuery(self, uuids: [Self.service]) == kIOReturnSuccess else {
                    reset("Sony service discovery failed")
                    return
                }
            }
        case .discovering, .opening:
            if device?.isConnected() != true { reset("Headphones disconnected", delay: 1) }
            else if now >= deadline { reset("Bluetooth control channel timed out") }
        case .active:
            guard device?.isConnected() == true else { reset("Headphones disconnected", delay: 1); return }
            transmit(session.tick(at: now))
            if phase == .active && now >= nextRefresh {
                nextRefresh = now + 45
                transmit(session.refresh(at: now))
            }
            publish()
        }
    }

    private func channelID(_ device: IOBluetoothDevice) -> BluetoothRFCOMMChannelID? {
        var id: BluetoothRFCOMMChannelID = 0
        guard let record = device.getServiceRecord(for: Self.service),
              record.getRFCOMMChannelID(&id) == kIOReturnSuccess, id > 0 else { return nil }
        return id
    }

    @objc private func sdpQueryComplete(_ candidate: IOBluetoothDevice, status result: IOReturn) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.phase == .discovering, candidate === self.device else { return }
            if result == kIOReturnSuccess, let id = self.channelID(candidate) { self.open(candidate, channelID: id) }
            else { self.reset("Sony MDR v2 Bluetooth service unavailable") }
        }
    }

    private func open(_ candidate: IOBluetoothDevice, channelID: BluetoothRFCOMMChannelID) {
        guard candidate.isConnected() else { reset("Headphones disconnected", delay: 1); return }
        status = "Opening Sony control channel…"
        deadline = now + 12
        phase = .opening
        var opened: IOBluetoothRFCOMMChannel?
        let result = candidate.openRFCOMMChannelAsync(&opened, withChannelID: channelID, delegate: self)
        if result == kIOReturnSuccess, let opened {
            channel = opened
        } else {
            opened?.setDelegate(nil)
            opened?.close()
            reset(String(format: "Could not open Sony control channel (0x%08X)", UInt32(bitPattern: result)))
        }
    }

    func rfcommChannelOpenComplete(_ opened: IOBluetoothRFCOMMChannel!, status result: IOReturn) {
        DispatchQueue.main.async { [weak self] in
            guard let self, opened === self.channel, self.phase == .opening else { return }
            guard result == kIOReturnSuccess else { self.reset("Sony control channel failed to open"); return }
            self.phase = .active
            self.nextRefresh = self.now + 45
            self.status = "Negotiating Sony MDR v2…"
            self.transmit(self.session.start(at: self.now))
            self.publish()
        }
    }

    func rfcommChannelData(_ source: IOBluetoothRFCOMMChannel!, data pointer: UnsafeMutableRawPointer!, length: Int) {
        guard let pointer, length > 0 else { return }
        let bytes = Array(UnsafeRawBufferPointer(start: pointer, count: length))
        DispatchQueue.main.async { [weak self] in
            guard let self, source === self.channel, self.phase == .active else { return }
            self.transmit(self.session.receive(bytes, at: self.now))
            self.publish()
        }
    }

    func rfcommChannelClosed(_ source: IOBluetoothRFCOMMChannel!) {
        DispatchQueue.main.async { [weak self] in
            guard let self, source === self.channel, self.phase == .active || self.phase == .opening else { return }
            self.reset("Sony control channel closed", delay: 3)
        }
    }

    private func transmit(_ frames: [MDRFrame]) {
        if demo {
            var pending = frames
            while !pending.isEmpty {
                let inbound = demoValues.respond(to: pending.removeFirst(), sequence: &demoSequence)
                for frame in inbound { pending += session.receive(frame.encoded(), at: now) }
            }
            return
        }

        guard let channel else { return }
        let mtu = Int(channel.getMTU())
        guard mtu > 0 else { reset("Invalid RFCOMM transfer size"); return }
        for frame in frames {
            var bytes = frame.encoded()
            let size = bytes.count
            let result = bytes.withUnsafeMutableBytes { data -> IOReturn in
                guard let base = data.baseAddress else { return kIOReturnBadArgument }
                for offset in stride(from: 0, to: size, by: mtu) {
                    let result = channel.writeSync(base.advanced(by: offset), length: UInt16(min(mtu, size - offset)))
                    if result != kIOReturnSuccess { return result }
                }
                return kIOReturnSuccess
            }
            if result != kIOReturnSuccess {
                reset(String(format: "RFCOMM write failed (0x%08X)", UInt32(bitPattern: result)))
                return
            }
        }
    }

    private func publish() {
        if let error = session.error { reset(error); return }
        if state != session.state { state = session.state }
        if ready != session.ready { ready = session.ready }
        if busy != session.busy { busy = session.busy }
        if notice != session.notice { notice = session.notice }
        if rejectedFrames != session.rejectedFrames { rejectedFrames = session.rejectedFrames }
        if ready {
            let label = demo ? "Demo headset" : (device?.nameOrAddress ?? "WH-1000XM5")
            if status != label { status = label }
        }
    }

    private func reset(_ message: String, delay: TimeInterval = 10) {
        let previous = channel
        channel = nil
        device = nil
        phase = .waiting
        previous?.setDelegate(nil)
        previous?.close()
        session = MDRSession()
        state = DeviceState()
        ready = false
        busy = false
        notice = nil
        rejectedFrames = 0
        status = message
        nextAttempt = now + delay
    }
}
