import Foundation

struct MDRSession {
    private struct Command {
        var kind = MDRFrame.settings
        let payload: [UInt8]
        var readOnly = true
        var acknowledgedNotice: String?
    }

    private struct Flight {
        let command: Command
        let frame: MDRFrame
        var sentAt: TimeInterval
        var retried = false
    }

    private struct Verification {
        let change: Change
        var deadline: TimeInterval?
        var acceptedAlerts: Set<UInt8> = []
    }

    private var stream = MDRStream()
    private var sequence: UInt8 = 0
    private var queue: [Command] = []
    private var flight: Flight?
    private var lastInbound: MDRFrame?
    private var handshakeDeadline: TimeInterval?
    private var verification: Verification?
    private var canQueryHosts = false
    private var settingsFunctions: Set<UInt8>?
    private var extendedFunctionsKnown = false
    private(set) var state = DeviceState()
    private(set) var ready = false
    private(set) var error: String?
    private(set) var notice: String?
    var busy: Bool { flight != nil || !queue.isEmpty || verification != nil }
    var rejectedFrames: Int { stream.rejected }

    mutating func start(at now: TimeInterval) -> [MDRFrame] {
        guard handshakeDeadline == nil, !ready else { return [] }
        handshakeDeadline = now + 7
        queue.append(Command(payload: [0, 0]))
        return pump(at: now)
    }

    mutating func receive(_ bytes: [UInt8], at now: TimeInterval) -> [MDRFrame] {
        guard error == nil else { return [] }
        var output: [MDRFrame] = []
        for frame in stream.read(bytes) {
            if frame.kind == MDRFrame.ack {
                if frame.payload.isEmpty, let flight, frame.sequence == flight.frame.sequence ^ 1 {
                    sequence = frame.sequence
                    self.flight = nil
                    if !flight.command.readOnly { verification?.deadline = now + 4 }
                    if let acknowledged = flight.command.acknowledgedNotice { notice = acknowledged }
                }
                continue
            }

            output.append(MDRFrame(kind: MDRFrame.ack, sequence: frame.sequence ^ 1, payload: []))
            guard frame != lastInbound else { continue }
            lastInbound = frame

            if frame.kind == MDRFrame.settings {
                if !ready {
                    if frame.payload.first == 1 {
                        guard frame.payload.count == 8 else {
                            error = "The headset did not report Sony MDR v2."
                            break
                        }
                        ready = true
                        handshakeDeadline = nil
                        queue += Feature.baseline.compactMap { query($0) }
                        if frame.payload[6] == 0 { queue.append(Command(payload: [0x06, 0])) }
                        canQueryHosts = frame.payload[7] == 0
                        if canQueryHosts { queue.append(Command(kind: MDRFrame.extended, payload: [0x06, 0])) }
                    }
                } else if frame.payload.first == 0x99 {
                    receiveAlert(frame.payload)
                } else if let feature = state.apply(frame.payload) {
                    confirm(feature)
                } else {
                    receiveSettingCapabilities(frame.payload)
                }
            } else if frame.kind == MDRFrame.extended, ready, canQueryHosts {
                receiveExtended(frame.payload)
            }
        }
        return output + pump(at: now)
    }

    mutating func set(_ change: Change, at now: TimeInterval) -> [MDRFrame] {
        guard ready, error == nil, !busy, !change.matches(state),
              let payload = change.command(against: state), let readback = query(change.feature) else { return [] }
        notice = nil
        verification = Verification(change: change)
        queue = [Command(kind: readback.kind, payload: payload, readOnly: false), readback]
        return pump(at: now)
    }

    mutating func skip(_ direction: TrackDirection, at now: TimeInterval) -> [MDRFrame] {
        guard ready, error == nil, !busy, state.playingMedia != nil,
              let readback = query(.playingMedia) else { return [] }
        notice = nil
        queue = [Command(payload: [0xa4, 1, 0, direction.rawValue], readOnly: false,
                         acknowledgedNotice: "Headset acknowledged the track command"),
                 readback]
        return pump(at: now)
    }

    mutating func refresh(at now: TimeInterval, all: Bool = false) -> [MDRFrame] {
        guard ready, error == nil, !busy else { return [] }
        let features: [Feature] = all ? Feature.baseline + [.touchPanel, .multipoint, .voiceGuidance, .connectionPriority] : [.battery, .codec]
        queue += (features + [.volume, .playingMedia, .playbackSource]).compactMap { query($0) }
        return pump(at: now)
    }

    mutating func tick(at now: TimeInterval) -> [MDRFrame] {
        guard error == nil else { return [] }
        if let handshakeDeadline, now >= handshakeDeadline {
            error = "MDR handshake timed out. Close Sony Sound Connect on other devices and try again."
            return []
        }
        if let deadline = verification?.deadline, now >= deadline {
            verification = nil
            notice = "The headset did not confirm the change."
        }
        guard var flight, now - flight.sentAt >= 1.5 else { return [] }
        if flight.command.readOnly, !flight.retried {
            flight.retried = true
            flight.sentAt = now
            self.flight = flight
            return [flight.frame]
        }
        error = flight.command.readOnly ? "The headset stopped acknowledging requests."
                                        : "The headset did not acknowledge the change."
        return []
    }

    private mutating func pump(at now: TimeInterval) -> [MDRFrame] {
        guard error == nil, flight == nil, !queue.isEmpty else { return [] }
        let command = queue.removeFirst()
        let frame = MDRFrame(kind: command.kind, sequence: sequence, payload: command.payload)
        flight = Flight(command: command, frame: frame, sentAt: now)
        return [frame]
    }

    private func query(_ feature: Feature) -> Command? {
        feature.query(in: state).map {
            Command(kind: feature.table, payload: $0)
        }
    }

    private func functions(_ p: [UInt8]) -> Set<UInt8>? {
        guard p.count >= 3, p[0] == 0x07, p[1] == 0, p.count == 3 + 2 * Int(p[2]) else { return nil }
        return Set(stride(from: 3, to: p.count, by: 2).map { p[$0] })
    }

    private mutating func confirm(_ feature: Feature) {
        guard let verification, verification.deadline != nil,
              verification.change.feature == feature, verification.change.matches(state) else { return }
        self.verification = nil
        notice = "Confirmed by headset"
    }

    private mutating func receiveSettingCapabilities(_ p: [UInt8]) {
        if settingsFunctions == nil, let functions = functions(p) {
            settingsFunctions = functions
            if functions.contains(0x90) { queue.append(Command(payload: [0x94, 0, 0])) }
            let slots = functions.intersection(Set(UInt8(0xd1)...UInt8(0xd4))).sorted()
            queue += slots.map { Command(payload: [0xd0, $0, 1]) }
            state.volumeSupported = functions.contains { (0xa1...0xa4).contains($0) }
            if let readVolume = query(.volume) { queue.append(readVolume) }
            if let readPlayback = query(.playingMedia) { queue.append(readPlayback) }
            if functions.contains(0xe1) { state.connectionPriorityType = 0 }
            else if functions.contains(0xe3) { state.connectionPriorityType = 2 }
            if let readPriority = query(.connectionPriority) { queue.append(readPriority) }
            return
        }
        guard p.count >= 6, p[0] == 0xd1, p[2] == 0,
              (0xd1...0xd4).contains(p[1]), settingsFunctions?.contains(p[1]) == true else { return }
        let end = 5 + Int(p[4])
        guard end < p.count, end + 1 + Int(p[end]) <= p.count else { return }
        switch String(decoding: p[5..<end], as: UTF8.self) {
        case "TOUCH_PANEL_SETTING" where state.touchPanelSlot == nil:
            state.touchPanelSlot = p[1]
            if let read = query(.touchPanel) { queue.append(read) }
        case "MULTIPOINT_SETTING" where state.multipointSlot == nil:
            state.multipointSlot = p[1]
            if let read = query(.multipoint) { queue.append(read) }
        default: break
        }
    }

    private mutating func receiveAlert(_ p: [UInt8]) {
        guard p.count == 4, p[1] == 0, p[3] == 1, var verification, verification.deadline != nil,
              verification.change.acceptsAlert(p[2]),
              verification.acceptedAlerts.insert(p[2]).inserted,
              let readback = query(verification.change.feature) else { return }
        self.verification = verification
        queue.removeAll { $0.payload == readback.payload && $0.kind == readback.kind }
        queue.insert(contentsOf: [Command(payload: [0x98, 0, p[2], 1], readOnly: false), readback], at: 0)
    }

    private mutating func receiveExtended(_ p: [UInt8]) {
        if !extendedFunctionsKnown, let functions = functions(p) {
            extendedFunctionsKnown = true
            if functions.contains(0x32) || functions.contains(0x33) { state.hostListType = 2 }
            else if functions.contains(0x30) { state.hostListType = 0 }
            state.sourceSwitchSupported = functions.contains(0x31) && state.hostListType != nil
            if functions.contains(0x41) || functions.contains(0x42) { state.voiceGuidanceType = 1 }
            else if functions.contains(0x40) { state.voiceGuidanceType = 0 }
            else if functions.contains(0x44) { state.voiceGuidanceType = 2 }
            else if functions.contains(0x45) { state.voiceGuidanceType = 3 }
            if let readVoiceGuidance = query(.voiceGuidance) { queue.append(readVoiceGuidance) }
            if let readHosts = query(.playbackSource) { queue.append(readHosts) }
        } else if p.count >= 3, (p[0] == 0x47 || p[0] == 0x49), p[1] == state.voiceGuidanceType, p[2] <= 1 {
            if p[1] == 2, p.count < 4 { return }
            if p.count >= 4 { state.voiceGuidanceLanguage = p[3] }
            state.voiceGuidance = p[2] == 0
            confirm(.voiceGuidance)
        } else if let type = state.hostListType, state.applyHosts(p, type: type) {
            confirm(.playbackSource)
        } else if state.sourceSwitchSupported, p.count == 20, p[0] == 0x3d, p[1] == 1,
                  let hosts = state.hosts {
            let address = String(decoding: p.dropFirst(3), as: UTF8.self).uppercased()
            if p[2] == 0, hosts.contains(where: { $0.address.uppercased() == address }) {
                state.hosts = hosts.map { host in
                    var updated = host
                    updated.playing = host.address.uppercased() == address
                    return updated
                }
                confirm(.playbackSource)
            } else if let verification, verification.deadline != nil,
                      case let .playbackSource(target) = verification.change, target.uppercased() == address {
                self.verification = nil
                switch p[2] {
                case 2: notice = "The headset is handling a call."
                case 3: notice = "The selected host has no Bluetooth audio connection."
                case 4: notice = "The headset is using its voice assistant."
                default: notice = "The headset declined the source switch."
                }
            }
        }
    }
}
