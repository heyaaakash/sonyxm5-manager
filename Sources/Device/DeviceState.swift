import Foundation

enum ListeningMode: String, CaseIterable, Codable {
    case anc = "Noise Cancelling", ambient = "Ambient", off = "Off"
}

struct NoiseControl: Equatable, Codable {
    var mode: ListeningMode
    var level: Int
    var focus: Bool
}

struct Equalizer: Equatable, Codable {
    var preset: UInt8
    var levels: [Int]
    static let frequencies = ["Clear Bass", "400 Hz", "1 kHz", "2.5 kHz", "6.3 kHz", "16 kHz"]
    static let presets: [(UInt8, String)] = [
        (0, "Off"), (0x10, "Bright"), (0x11, "Excited"), (0x12, "Mellow"),
        (0x13, "Relaxed"), (0x14, "Vocal"), (0x15, "Treble Boost"), (0x16, "Bass Boost"),
        (0x17, "Speech"), (0xa0, "Manual"), (0xa1, "Custom 1"), (0xa2, "Custom 2")
    ]
}

struct ChatOptions: Equatable, Codable {
    var sensitivity: UInt8
    var duration: UInt8
    static let sensitivities = ["Automatic", "High", "Low"]
    static let durations = ["Short", "Standard", "Long", "Until manually cancelled"]
}

struct Battery: Equatable, Codable {
    let level: UInt8
    let charging: Bool
}

struct ConnectedHost: Equatable, Encodable {
    let address: String
    let name: String
    var playing: Bool

    enum CodingKeys: String, CodingKey { case name, playing }
}

enum TrackDirection: UInt8 {
    case next = 2
    case previous = 3
}

enum ConnectionPriority: UInt8, CaseIterable, Encodable {
    case soundQuality = 0
    case stableConnection = 1

    var title: String {
        switch self {
        case .soundQuality: return "Sound quality"
        case .stableConnection: return "Stable connection"
        }
    }
}

struct DeviceState: Equatable, Encodable {
    var firmware: String?
    var battery: Battery?
    var codec: String?
    var noise: NoiseControl?
    var equalizer: Equalizer?
    var speakToChat: Bool?
    var chatOptions: ChatOptions?
    var dsee: Bool?
    var wearPause: Bool?
    var autoOff: UInt8?
    var noiseButton: UInt8?
    var touchPanelEnabled: Bool?
    var multipointEnabled: Bool?
    var volume: UInt8?
    var playingMedia: Bool?
    var connectionPriority: ConnectionPriority?
    var connectionPriorityType: UInt8?
    var voiceGuidance: Bool?
    var voiceGuidanceType: UInt8?
    var voiceGuidanceLanguage: UInt8?
    var hosts: [ConnectedHost]?
    var touchPanelSlot: UInt8?
    var multipointSlot: UInt8?
    var volumeSupported = false
    var hostListType: UInt8?
    var sourceSwitchSupported = false

    enum CodingKeys: String, CodingKey {
        case firmware, battery, codec, noise, equalizer, speakToChat, chatOptions, dsee, wearPause, autoOff, noiseButton
        case touchPanelEnabled, multipointEnabled, volume, voiceGuidance, connectionPriority, playingMedia
    }
}

enum XM5 {
    static func recognizes(_ name: String) -> Bool {
        ["WH-1000XM5", "WH-1000XM5SA"].contains(name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
    }

    static let service = UUID(uuidString: "956C7B26-D49A-4BA8-B03F-B17D393CB6E2")!
}
