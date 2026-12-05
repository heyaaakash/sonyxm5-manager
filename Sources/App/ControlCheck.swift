import Foundation

enum ControlCheck {
    struct Result: Encodable {
        let control: String
        let changeConfirmed: Bool
        let originalRestored: Bool
        var detail: String? = nil
        var attempted = true
    }

    static func run(_ manager: BluetoothManager) -> [Result] {
        let original = manager.state
        var results: [Result] = []
        if let noise = original.noise {
            var verified = true
            for mode in [ListeningMode.anc, .off, .ambient] where mode != noise.mode {
                var target = noise
                target.mode = mode
                if !apply(.noise(target), to: manager) {
                    verified = false
                    break
                }
            }
            results.append(Result(control: "Listening modes", changeConfirmed: verified,
                                  originalRestored: apply(.noise(noise), to: manager)))
        }
        if let eq = original.equalizer, Equalizer.presets.contains(where: { $0.0 == eq.preset }) {
            results.append(roundTrip("EQ preset", change: .preset(eq.preset == 0 ? 0x10 : 0),
                                     restore: .preset(eq.preset), manager: manager))
        }
        if let enabled = original.speakToChat {
            results.append(roundTrip("Speak-to-Chat", change: .speakToChat(!enabled),
                                     restore: .speakToChat(enabled), manager: manager))
        }
        return results
    }

    enum AddedControl: String, CaseIterable {
        case touchLock, multipoint, volume, voiceGuidance, connectionPriority, playback
    }

    static func run(_ controls: [AddedControl], on manager: BluetoothManager) -> [Result] {
        controls.map { control in
            let current = manager.state
            switch control {
            case .touchLock:
                guard let enabled = current.touchPanelEnabled else {
                    return unavailable("Touch lock", "The headset did not report the touch panel setting.")
                }
                return roundTrip("Touch lock", change: .touchPanel(!enabled), restore: .touchPanel(enabled),
                                 manager: manager)
            case .multipoint:
                let title = "Multipoint source switching"
                if current.multipointEnabled == false {
                    return unavailable(title, "Enable multipoint and connect two audio devices.")
                }
                guard current.sourceSwitchSupported else {
                    return unavailable(title, "The headset did not advertise source switching.")
                }
                guard let hosts = current.hosts, hosts.count > 1 else {
                    return unavailable(title, "Connect a second audio device to the headset with multipoint enabled.")
                }
                guard let original = hosts.first(where: \.playing),
                      let alternate = hosts.first(where: { $0.address != original.address }) else {
                    return unavailable(title, "Start playback on one connected device so the original source can be restored.")
                }
                return roundTrip(title, change: .playbackSource(alternate.address),
                                 restore: .playbackSource(original.address), manager: manager)
            case .playback:
                guard let playing = current.playingMedia else {
                    return unavailable("Play and pause", "Start media on an audio host before testing playback.")
                }
                return roundTrip("Play and pause", change: .playingMedia(!playing), restore: .playingMedia(playing),
                                 manager: manager)
            case .connectionPriority:
                guard let priority = current.connectionPriority else {
                    return unavailable("Connection priority", "The headset did not report connection priority.")
                }
                let alternate: ConnectionPriority = priority == .soundQuality ? .stableConnection : .soundQuality
                return roundTrip("Connection priority", change: .connectionPriority(alternate),
                                 restore: .connectionPriority(priority), manager: manager)
            case .voiceGuidance:
                guard let enabled = current.voiceGuidance else {
                    return unavailable("Voice guidance", "The headset did not report voice guidance settings.")
                }
                return roundTrip("Voice guidance", change: .voiceGuidance(!enabled), restore: .voiceGuidance(enabled),
                                 manager: manager)
            case .volume:
                guard let level = current.volume else {
                    return unavailable("Headphone volume", "The headset did not report its volume.")
                }
                return roundTrip("Headphone volume", change: .volume(level == 0 ? 1 : level - 1),
                                 restore: .volume(level), manager: manager)
            }
        }
    }

    private static func unavailable(_ control: String, _ detail: String) -> Result {
        Result(control: control, changeConfirmed: false, originalRestored: false, detail: detail, attempted: false)
    }

    private static func roundTrip(_ control: String, change: Change, restore: Change, manager: BluetoothManager) -> Result {
        let verified = apply(change, to: manager)
        let failure = verified ? nil : manager.notice ?? "The headset did not confirm the change."
        let restored = apply(restore, to: manager)
        let detail = restored ? failure : "The headset did not confirm restoration of the original setting."
        return Result(control: control, changeConfirmed: verified, originalRestored: restored, detail: detail)
    }

    static func apply(_ change: Change, to manager: BluetoothManager) -> Bool {
        let expiry = ProcessInfo.processInfo.systemUptime + 17
        while ProcessInfo.processInfo.systemUptime < expiry {
            if manager.ready && !manager.busy && change.command(against: manager.state) != nil { break }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        guard manager.ready, !manager.busy, change.command(against: manager.state) != nil else { return false }
        if change.matches(manager.state) { return true }
        manager.change(change)
        let mayReconnect = change.mayReconnect
        let confirmation = ProcessInfo.processInfo.systemUptime + (mayReconnect ? 32 : 7)
        while ProcessInfo.processInfo.systemUptime < confirmation {
            if manager.ready && !manager.busy {
                if change.matches(manager.state) { return true }
                if !mayReconnect || manager.notice != nil { return false }
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        return false
    }
}
