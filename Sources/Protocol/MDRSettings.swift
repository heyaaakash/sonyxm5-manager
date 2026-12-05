import Foundation

enum Feature: String {
    case firmware, battery, codec, noise, equalizer, speakToChat, chatOptions, dsee, wearPause, autoOff, noiseButton

    case touchPanel, multipoint, volume, playbackSource, voiceGuidance, connectionPriority, playingMedia

    static let baseline: [Self] = [.firmware, .battery, .codec, .noise, .equalizer, .speakToChat,
                                   .chatOptions, .dsee, .wearPause, .autoOff, .noiseButton]

    var table: UInt8 {
        switch self {
        case .playbackSource, .voiceGuidance: return MDRFrame.extended
        default: return MDRFrame.settings
        }
    }

    func query(in state: DeviceState) -> [UInt8]? {
        switch self {
        case .firmware: return [0x04, 0x02]
        case .battery: return [0x22, 0x00]
        case .codec: return [0x12, 0x02]
        case .noise: return [0x66, 0x17]
        case .equalizer: return [0x56, 0x00]
        case .speakToChat: return [0xf6, 0x0c]
        case .chatOptions: return [0xfa, 0x0c]
        case .dsee: return [0xe6, 0x01]
        case .wearPause: return [0xf6, 0x01]
        case .autoOff: return [0x26, 0x05]
        case .noiseButton: return [0x66, 0x30]
        case .touchPanel: return state.touchPanelSlot.map { [0xd6, $0] }
        case .multipoint: return state.multipointSlot.map { [0xd6, $0] }
        case .volume: return state.volumeSupported ? [0xa6, 0x20] : nil
        case .playingMedia: return state.volumeSupported ? [0xa2, 1] : nil
        case .playbackSource: return state.hostListType.map { [0x36, $0] }
        case .voiceGuidance: return state.voiceGuidanceType.map { [0x46, $0] }
        case .connectionPriority: return state.connectionPriorityType.map { [0xe6, $0] }
        }
    }
}

enum Change {
    case noise(NoiseControl), preset(UInt8), bands([Int])
    case speakToChat(Bool), chatOptions(ChatOptions), dsee(Bool), wearPause(Bool), autoOff(Bool), noiseButton(UInt8)

    case touchPanel(Bool), multipoint(Bool), volume(UInt8), playbackSource(String), voiceGuidance(Bool)

    case connectionPriority(ConnectionPriority), playingMedia(Bool)

    var mayReconnect: Bool { feature == .touchPanel || feature == .multipoint || feature == .connectionPriority }

    func acceptsAlert(_ code: UInt8) -> Bool {
        switch self {
        case let .touchPanel(enabled): return (enabled ? 0x0c...0x0d : 0x0a...0x0b).contains(code)
        case .multipoint(true): return [0x06, 0x07, 0x70].contains(code)
        case .multipoint(false): return code == 0x07
        case .connectionPriority(.soundQuality): return code == 0x00 || code == 0x1c
        case .connectionPriority(.stableConnection): return code == 0x00
        default: return false
        }
    }

    var feature: Feature {
        switch self {
        case .noise: return .noise
        case .preset, .bands: return .equalizer
        case .speakToChat: return .speakToChat
        case .chatOptions: return .chatOptions
        case .dsee: return .dsee
        case .wearPause: return .wearPause
        case .autoOff: return .autoOff
        case .noiseButton: return .noiseButton
        case .touchPanel: return .touchPanel
        case .multipoint: return .multipoint
        case .volume: return .volume
        case .playbackSource: return .playbackSource
        case .voiceGuidance: return .voiceGuidance
        case .connectionPriority: return .connectionPriority
        case .playingMedia: return .playingMedia
        }
    }

    func command(against state: DeviceState) -> [UInt8]? {
        switch self {
        case let .noise(noise) where state.noise != nil && (1...20).contains(noise.level):
            return [0x68, 0x17, 1, noise.mode == .off ? 0 : 1, noise.mode == .ambient ? 1 : 0,
                    noise.focus ? 1 : 0, UInt8(noise.level)]
        case let .preset(code) where state.equalizer != nil && Equalizer.presets.contains(where: { $0.0 == code }):
            return [0x58, 0x00, code, 0]
        case let .bands(levels) where state.equalizer != nil && levels.count == 6 && levels.allSatisfy({ (-10...10).contains($0) }):
            return [0x58, 0x00, 0xa0, 6] + levels.map { UInt8($0 + 10) }
        case let .speakToChat(on) where state.speakToChat != nil:
            return [0xf8, 0x0c, on ? 0 : 1, 1]
        case let .chatOptions(options) where state.chatOptions != nil && options.sensitivity < 3 && options.duration < 4:
            return [0xfc, 0x0c, options.sensitivity, options.duration]
        case let .dsee(on) where state.dsee != nil:
            return [0xe8, 0x01, on ? 1 : 0]
        case let .wearPause(on) where state.wearPause != nil:
            return [0xf8, 0x01, on ? 0 : 1]
        case let .autoOff(on) where state.autoOff != nil:
            return [0x28, 0x05, on ? 0x10 : 0x11, 0]
        case let .noiseButton(code) where state.noiseButton != nil && (1...4).contains(code):
            return [0x68, 0x30, code]
        case let .touchPanel(enabled) where state.touchPanelEnabled != nil:
            guard let slot = state.touchPanelSlot else { return nil }
            return [0xd8, slot, 0, enabled ? 0 : 1]
        case let .multipoint(enabled) where state.multipointEnabled != nil:
            guard let slot = state.multipointSlot else { return nil }
            return [0xd8, slot, 0, enabled ? 0 : 1]
        case let .volume(level) where state.volume != nil && level <= 30:
            return [0xa8, 0x20, level]
        case let .playingMedia(playing) where state.playingMedia != nil:
            return [0xa4, 1, 0, playing ? 7 : 1]
        case let .connectionPriority(priority) where state.connectionPriority != nil:
            guard let type = state.connectionPriorityType else { return nil }
            return [0xe8, type, priority.rawValue]
        case let .voiceGuidance(enabled) where state.voiceGuidance != nil:
            guard let type = state.voiceGuidanceType else { return nil }
            let setting: [UInt8] = [0x48, type, enabled ? 0 : 1]
            guard type == 2 else { return setting }
            return state.voiceGuidanceLanguage.map { setting + [$0] }
        case let .playbackSource(address) where state.sourceSwitchSupported && (state.hosts?.count ?? 0) > 1:
            guard let target = state.hosts?.first(where: { $0.address == address }) else { return nil }
            return [0x3c, 0x01] + Array(target.address.utf8)
        default: return nil
        }
    }

    func matches(_ state: DeviceState) -> Bool {
        switch self {
        case let .noise(value):
            guard let reported = state.noise, value.mode == reported.mode else { return false }
            return value.mode != .ambient || value == reported
        case let .preset(value): return state.equalizer?.preset == value
        case let .bands(values): return state.equalizer?.preset == 0xa0 && state.equalizer?.levels == values
        case let .speakToChat(value): return state.speakToChat == value
        case let .chatOptions(value): return state.chatOptions == value
        case let .dsee(value): return state.dsee == value
        case let .wearPause(value): return state.wearPause == value
        case let .autoOff(value): return state.autoOff == (value ? 0x10 : 0x11)
        case let .noiseButton(value): return state.noiseButton == value
        case let .touchPanel(value): return state.touchPanelEnabled == value
        case let .multipoint(value): return state.multipointEnabled == value
        case let .volume(value): return state.volume == value
        case let .voiceGuidance(enabled): return state.voiceGuidance == enabled
        case let .connectionPriority(priority): return state.connectionPriority == priority
        case let .playingMedia(playing): return state.playingMedia == playing
        case let .playbackSource(address): return state.hosts?.contains { $0.address == address && $0.playing } == true
        }
    }
}

extension DeviceState {
    mutating func apply(_ p: [UInt8]) -> Feature? {
        guard p.count >= 2 else { return nil }
        let type = p[1]
        switch p[0] {
        case 0x05 where type == 2 && p.count > 3 && p.count == 3 + Int(p[2]):
            guard let version = String(bytes: p.dropFirst(3), encoding: .ascii),
                  version.utf8.allSatisfy({ (32...126).contains($0) }) else { return nil }
            firmware = version
            return .firmware
        case 0x23, 0x25:
            guard type == 0, p.count == 4, p[2] <= 100, p[3] <= 1 else { return nil }
            battery = Battery(level: p[2], charging: p[3] == 1)
            return .battery
        case 0x13, 0x15:
            guard type == 2, p.count == 3 else { return nil }
            codec = [0x01: "SBC", 0x02: "AAC", 0x10: "LDAC"][p[2]] ?? String(format: "0x%02X", p[2])
            return .codec
        case 0x67, 0x69:
            if type == 0x30, p.count == 3, (1...4).contains(p[2]) {
                noiseButton = p[2]
                return .noiseButton
            }
            guard type == 0x17, p.count == 7, p[2] == 1, p[3...5].allSatisfy({ $0 <= 1 }),
                  (1...20).contains(p[6]) || (p[3] == 0 && p[6] == 0) else { return nil }
            noise = NoiseControl(mode: p[3] == 0 ? .off : (p[4] == 0 ? .anc : .ambient),
                                 level: max(Int(p[6]), 1), focus: p[5] == 1)
            return .noise
        case 0x57, 0x59:
            guard type == 0, p.count == 10, p[3] == 6, p[4...].allSatisfy({ $0 <= 20 }) else { return nil }
            equalizer = Equalizer(preset: p[2], levels: p[4...].map { Int($0) - 10 })
            return .equalizer
        case 0xf7, 0xf9:
            guard p.count >= 3, p[2] <= 1 else { return nil }
            if type == 0x0c { speakToChat = p[2] == 0; return .speakToChat }
            if type == 0x01, p.count == 3 { wearPause = p[2] == 0; return .wearPause }
            return nil
        case 0xfb, 0xfd:
            guard type == 0x0c, p.count == 4, p[2] < 3, p[3] < 4 else { return nil }
            chatOptions = ChatOptions(sensitivity: p[2], duration: p[3])
            return .chatOptions
        case 0xd7, 0xd9:
            guard p.count == 4, p[2] == 0, p[3] <= 1 else { return nil }
            if type == touchPanelSlot { touchPanelEnabled = p[3] == 0; return .touchPanel }
            if type == multipointSlot { multipointEnabled = p[3] == 0; return .multipoint }
            return nil
        case 0xa3, 0xa5:
            guard volumeSupported, type == 1, p.count == 5 else { return nil }
            if p[2] != 0 || p[4] != 0 || p[3] == 0 || p[3] > 3 { playingMedia = nil }
            else { playingMedia = p[3] == 1 }
            return .playingMedia
        case 0xa7, 0xa9:
            guard volumeSupported, type == 0x20, p.count == 3, p[2] <= 30 else { return nil }
            volume = p[2]
            return .volume
        case 0xe7, 0xe9:
            guard p.count >= 3, p[2] <= 1 else { return nil }
            if type == 1, p.count == 3 { dsee = p[2] == 1; return .dsee }
            if type == connectionPriorityType {
                connectionPriority = ConnectionPriority(rawValue: p[2])
                return .connectionPriority
            }
            return nil
        case 0x27, 0x29:
            guard type == 5, p.count >= 3, p[2] <= 4 || p[2] == 0x10 || p[2] == 0x11 else { return nil }
            autoOff = p[2]
            return .autoOff
        default: return nil
        }
    }

    @discardableResult
    mutating func applyHosts(_ p: [UInt8], type: UInt8) -> Bool {
        guard p.count >= 4, p[0] == 0x37 || p[0] == 0x39, p[1] == type else { return false }
        var offset = 3
        var decoded: [(String, String, UInt8)] = []
        var addresses: Set<String> = []
        var connectedSlots: Set<UInt8> = []
        for _ in 0..<p[2] {
            let metadata = type == 2 ? 22 : 19
            guard p.count >= offset + metadata else { return false }
            let address = String(decoding: p[offset..<(offset + 17)], as: UTF8.self)
            let slot = p[offset + 17]
            let size = Int(p[offset + metadata - 1])
            offset += metadata
            guard p.count >= offset + size,
                  Self.validAddress(address), addresses.insert(address.uppercased()).inserted,
                  slot == 0 || connectedSlots.insert(slot).inserted else { return false }
            let name = String(decoding: p[offset..<(offset + size)], as: UTF8.self)
            decoded.append((address, name, slot))
            offset += size
        }
        guard p.count == offset + 1 else { return false }
        hosts = decoded.compactMap { address, name, slot in
            guard slot != 0 else { return nil }
            return ConnectedHost(address: address, name: name.isEmpty ? "Bluetooth device" : name, playing: slot == p[offset])
        }
        return true
    }

    private static func validAddress(_ address: String) -> Bool {
        let segments = address.utf8.split(separator: 0x3a)
        return address.utf8.count == 17 && segments.count == 6 && segments.allSatisfy { segment in
            segment.count == 2 && segment.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
        }
    }
}
