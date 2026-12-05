import SwiftUI

enum PanelSection: String, CaseIterable {
    case listen = "Listen"
    case sound = "Sound"
    case device = "Device"

    var symbol: String {
        switch self {
        case .listen: return "headphones"
        case .sound: return "waveform"
        case .device: return "slider.horizontal.3"
        }
    }
}

final class PanelDraft: ObservableObject {
    @Published var section: PanelSection = .listen
    @Published var ambient = 12.0
    @Published var levels = Array(repeating: 0.0, count: 6)
    @Published var volume = 0.0
}

struct HeadphonePanel: View {
    static let size = CGSize(width: 382, height: 492)

    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var model: BluetoothManager
    @ObservedObject var draft: PanelDraft

    private var palette: PanelPalette { PanelPalette(dark: colorScheme == .dark) }
    private var state: DeviceState { model.state }

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.ready {
                navigation
                ScrollView {
                    VStack(spacing: 10) {
                        switch draft.section {
                        case .listen: listen
                        case .sound: sound
                        case .device: device
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }
                .id(draft.section)
            } else {
                disconnected
            }
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(palette.background)
        .foregroundStyle(palette.text)
        .tint(palette.brass)
        .onChange(of: state.noise) { if let noise = $0 { draft.ambient = Double(noise.level) } }
        .onChange(of: state.equalizer) { if let equalizer = $0 { draft.levels = equalizer.levels.map(Double.init) } }
        .onChange(of: state.volume) { if let volume = $0 { draft.volume = Double(volume) } }
        .onChange(of: model.busy) { if !$0 { restoreLiveSliders() } }
        .onAppear {
            restoreLiveSliders()
            if let equalizer = state.equalizer { draft.levels = equalizer.levels.map(Double.init) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "headphones")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 29, height: 29)
                .background(palette.text, in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(palette.background)
                .accessibilityHidden(true)
            Text("XM5 Manager").font(.system(size: 14, weight: .semibold))
            Spacer()
            if let battery = state.battery {
                Label("\(battery.level)%", systemImage: batterySymbol(battery))
                    .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(palette.inset, in: Capsule())
                    .accessibilityLabel("Battery \(battery.level) percent\(battery.charging ? ", charging" : "")")
            }
            Menu {
                Button("Refresh Settings") { model.refresh() }
                    .disabled(!model.ready || model.busy)
                Divider()
                Button("Quit XM5 Manager") { NSApplication.shared.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 17))
                    .foregroundStyle(palette.muted)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("App actions")
            .help("Refresh or quit")
        }
        .padding(.horizontal, 16)
        .frame(height: 53)
    }

    private var navigation: some View {
        HStack(spacing: 4) {
            ForEach(PanelSection.allCases, id: \.self) { item in
                let selected = draft.section == item
                Button {
                    draft.section = item
                } label: {
                    Label(item.rawValue, systemImage: item.symbol)
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? palette.text : palette.muted)
                        .frame(maxWidth: .infinity, minHeight: 29)
                        .background(selected ? palette.surface : Color.clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(palette.inset, in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Control sections")
    }

    private var hero: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 15)
                .fill(LinearGradient(colors: [Color(red: 0.11, green: 0.11, blue: 0.10),
                                              Color(red: 0.22, green: 0.20, blue: 0.17)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            HStack {
                Spacer()
                HeadphoneArtwork().frame(width: 153, height: 102).padding(.trailing, 10)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("WH-1000XM5")
                    .font(.system(size: 26, weight: .semibold))
                    .tracking(-0.9)
                    .foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    Circle().fill(Color(red: 0.88, green: 0.73, blue: 0.52)).frame(width: 5, height: 5)
                        .accessibilityHidden(true)
                    Text(model.status == "Demo headset" ? "Demo mode" : "Connected")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(red: 0.87, green: 0.82, blue: 0.74))
            }
            .padding(.leading, 16)
        }
        .frame(height: 100)
    }

    @ViewBuilder private var listen: some View {
        hero
        if let noise = state.noise {
            PanelCard(palette) {
                VStack(alignment: .leading, spacing: 10) {
                    heading("Listening mode")
                    HStack(spacing: 6) {
                        modeTile(.anc, "Noise Cancelling", icon: "waveform", noise: noise)
                        modeTile(.ambient, "Ambient Sound", icon: "ear", noise: noise)
                        modeTile(.off, "Off", icon: "power", noise: noise)
                    }
                    if noise.mode == .ambient {
                        rule
                        valueSlider("Ambient level", value: $draft.ambient, in: 1...20) { value in
                            model.change(.noise(NoiseControl(mode: .ambient, level: value, focus: noise.focus)))
                        }
                        toggle("Focus on Voice", noise.focus) { focus in
                            .noise(NoiseControl(mode: .ambient, level: noise.level, focus: focus))
                        }
                    }
                }
            }.disabled(model.busy)
        } else {
            PanelCard(palette) {
                Text(model.busy ? "Reading listening mode…" : "Listening mode unavailable")
                    .font(.subheadline).foregroundStyle(palette.muted)
            }
        }
        if state.playingMedia != nil || state.volume != nil { playback }
    }

    private func modeTile(_ mode: ListeningMode, _ title: String, icon: String, noise: NoiseControl) -> some View {
        let selected = noise.mode == mode
        return Button {
            model.change(.noise(NoiseControl(mode: mode, level: noise.level, focus: noise.focus)))
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 15, weight: .medium))
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 10, weight: selected ? .semibold : .medium))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .foregroundStyle(selected ? palette.brass : palette.muted)
            .background(selected ? palette.tint : palette.inset, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9)
                .strokeBorder(selected ? palette.brass.opacity(0.35) : .clear).allowsHitTesting(false))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var playback: some View {
        PanelCard(palette) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    heading("Playback")
                    Spacer()
                    if let playing = state.playingMedia {
                        HStack(spacing: 4) {
                            mediaButton("backward.end.fill", "Previous track") { model.skip(.previous) }
                            mediaButton(playing ? "pause.fill" : "play.fill", playing ? "Pause" : "Play", primary: true) {
                                model.change(.playingMedia(!playing))
                            }
                            mediaButton("forward.end.fill", "Next track") { model.skip(.next) }
                        }
                    }
                }
                if state.volume != nil {
                    valueSlider("Headphone volume", value: $draft.volume, in: 0...30) { model.change(.volume(UInt8($0))) }
                }
            }
        }.disabled(model.busy)
    }

    private func mediaButton(_ symbol: String, _ title: String, primary: Bool = false,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold))
                .frame(width: 13)
        }
        .buttonStyle(PanelButtonStyle(palette: palette, filled: primary))
        .accessibilityLabel(title)
        .help(title)
    }

    private func connectedDevices(_ hosts: [ConnectedHost]) -> some View {
        PanelCard(palette) {
            VStack(alignment: .leading, spacing: 8) {
                heading("Connected devices")
                ForEach(hosts, id: \.address) { host in
                    HStack(spacing: 8) {
                        Image(systemName: host.playing ? "speaker.wave.2" : "link")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(host.playing ? palette.brass : palette.muted)
                            .frame(width: 16).accessibilityHidden(true)
                        Text(host.name).font(.system(size: 12)).lineLimit(1)
                        Spacer()
                        if host.playing {
                            Text("Playing").font(.system(size: 11, weight: .medium)).foregroundStyle(palette.brass)
                        } else if state.sourceSwitchSupported, hosts.count > 1 {
                            Button("Switch Audio") { model.change(.playbackSource(host.address)) }
                                .buttonStyle(PanelButtonStyle(palette: palette))
                                .disabled(model.busy)
                                .accessibilityLabel("Switch audio to \(host.name)")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var sound: some View {
        if let eq = state.equalizer {
            PanelCard(palette) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        heading("Equalizer")
                        Spacer()
                        Picker("Preset", selection: Binding(get: { eq.preset }, set: { model.change(.preset($0)) })) {
                            ForEach(Equalizer.presets, id: \.0) { preset in Text(preset.1).tag(preset.0) }
                            if !Equalizer.presets.contains(where: { $0.0 == eq.preset }) {
                                Text("Headset preset").tag(eq.preset)
                            }
                        }
                        .labelsHidden().fixedSize()
                    }
                    rule
                    ForEach(Equalizer.frequencies.indices, id: \.self) { index in
                        valueSlider(Equalizer.frequencies[index], value: $draft.levels[index], in: -10...10,
                                    signed: true, labelWidth: 62)
                    }
                    HStack {
                        Spacer()
                        Button("Apply Custom EQ") { model.change(.bands(draft.levels.map(Int.init))) }
                            .buttonStyle(PanelButtonStyle(palette: palette, filled: true))
                    }
                }
            }.disabled(model.busy)
        }
        if let enabled = state.dsee {
            PanelCard(palette) { toggle("DSEE Extreme", enabled, Change.dsee) }.disabled(model.busy)
        }
        if state.equalizer == nil, state.dsee == nil {
            PanelCard(palette) { unavailable("Sound settings unavailable") }
        }
    }

    @ViewBuilder private var device: some View {
        if let hosts = state.hosts, !hosts.isEmpty { connectedDevices(hosts) }
        if state.multipointEnabled != nil || state.connectionPriority != nil {
            PanelCard(palette) {
                VStack(alignment: .leading, spacing: 8) {
                    heading("Bluetooth")
                    if let enabled = state.multipointEnabled {
                        toggle("Multipoint", enabled, Change.multipoint)
                            .help("Connect to two devices simultaneously. Changes may briefly reconnect the headset.")
                    }
                    if let priority = state.connectionPriority {
                        settingPicker("Connection priority", value: priority, change: {
                            model.change(.connectionPriority($0))
                        }) {
                            ForEach(ConnectionPriority.allCases, id: \.self) { value in Text(value.title).tag(value) }
                        }
                        .help("Changing priority may briefly reconnect the headset.")
                    }
                }
            }.disabled(model.busy)
        }
        if state.speakToChat != nil || state.chatOptions != nil {
            PanelCard(palette) {
                VStack(alignment: .leading, spacing: 8) {
                    if let enabled = state.speakToChat { toggle("Speak-to-Chat", enabled, Change.speakToChat) }
                    if let options = state.chatOptions {
                        codePicker("Sensitivity", choices: ChatOptions.sensitivities, value: options.sensitivity) {
                            model.change(.chatOptions(ChatOptions(sensitivity: $0, duration: options.duration)))
                        }
                        codePicker("End conversation", choices: ChatOptions.durations, value: options.duration) {
                            model.change(.chatOptions(ChatOptions(sensitivity: options.sensitivity, duration: $0)))
                        }
                    }
                }
            }.disabled(model.busy)
        }
        if state.touchPanelEnabled != nil || state.voiceGuidance != nil || state.wearPause != nil ||
            state.autoOff != nil || state.noiseButton != nil {
            PanelCard(palette) {
                VStack(alignment: .leading, spacing: 8) {
                    heading("Headphone controls")
                    if let enabled = state.touchPanelEnabled { toggle("Touch sensor panel", enabled, Change.touchPanel) }
                    if let enabled = state.voiceGuidance { toggle("Voice guidance", enabled, Change.voiceGuidance) }
                    if let enabled = state.wearPause { toggle("Pause when taken off", enabled, Change.wearPause) }
                    if let option = state.autoOff {
                        settingPicker("Automatic power off", value: option, change: {
                            model.change(.autoOff($0 == 0x10))
                        }) {
                            Text("When taken off").tag(UInt8(0x10))
                            Text("Never").tag(UInt8(0x11))
                            if option <= 4 { Text("After \([5, 30, 60, 180, 15][Int(option)]) min").tag(option) }
                        }
                    }
                    if let option = state.noiseButton {
                        codePicker("NC/AMB button", choices: ["Noise Cancelling / Ambient / Off",
                                   "Noise Cancelling / Ambient", "Noise Cancelling / Off", "Ambient / Off"],
                                   value: option, offset: 1) { model.change(.noiseButton($0)) }
                    }
                }
            }.disabled(model.busy)
        }
        if state.firmware != nil || state.codec != nil || model.rejectedFrames > 0 {
            PanelCard(palette) {
                VStack(alignment: .leading, spacing: 7) {
                    heading("Device information")
                    if let firmware = state.firmware { detail("Firmware", firmware) }
                    if let codec = state.codec { detail("Bluetooth codec", codec) }
                    if model.rejectedFrames > 0 { detail("Rejected Bluetooth frames", String(model.rejectedFrames)) }
                }
            }
        }
    }

    private var disconnected: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: "headphones")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(palette.brass)
                .frame(width: 72, height: 72)
                .background(palette.tint, in: Circle())
                .accessibilityHidden(true)
            Text("Connect your XM5")
                .font(.system(size: 21, weight: .semibold)).tracking(-0.35)
                .accessibilityAddTraits(.isHeader)
            Text(model.status)
                .font(.system(size: 12))
                .foregroundStyle(palette.muted)
                .multilineTextAlignment(.center)
            HStack(spacing: 8) {
                Button("Bluetooth Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(PanelButtonStyle(palette: palette, filled: true))
                Button("Retry") { model.attach() }.buttonStyle(PanelButtonStyle(palette: palette))
            }
            .padding(.top, 4)
            Spacer()
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if model.busy {
                ProgressView().scaleEffect(0.55).frame(width: 12, height: 12).accessibilityHidden(true)
                Text("Updating headphones…")
            } else if let notice = model.notice {
                Text(notice).lineLimit(2)
            } else if let codec = state.codec, model.ready {
                Label(codec, systemImage: "waveform").accessibilityLabel("Bluetooth codec \(codec)")
            } else if model.ready {
                Label("Connected", systemImage: "link")
            }
            Spacer()
            if draft.section == .listen, let count = state.hosts?.count, count > 0 {
                Button {
                    draft.section = .device
                } label: {
                    Label(count == 1 ? "1 device" : "\(count) devices", systemImage: "link")
                        .padding(.horizontal, 5)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("View connected devices")
                .help("View connected devices")
                .padding(.trailing, 6)
            }
            if model.ready {
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.brass)
                    .disabled(model.busy)
                    .accessibilityLabel("Refresh settings")
                    .help("Refresh settings")
            }
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(palette.muted)
        .padding(.horizontal, 17)
        .frame(minHeight: model.ready ? 31 : 12)
    }

    private var rule: some View { Rectangle().fill(palette.border).frame(height: 1).accessibilityHidden(true) }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 13, weight: .semibold)).accessibilityAddTraits(.isHeader)
    }

    private func unavailable(_ title: String) -> some View {
        Text(title).font(.system(size: 12)).foregroundStyle(palette.muted)
    }

    private func detail(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(palette.muted)
            Spacer()
            Text(value).monospacedDigit()
        }.font(.system(size: 12))
    }

    private func toggle(_ title: String, _ value: Bool, _ change: @escaping (Bool) -> Change) -> some View {
        HStack {
            Text(title).font(.system(size: 12)).accessibilityHidden(true)
            Spacer()
            Toggle(title, isOn: Binding(get: { value }, set: { model.change(change($0)) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func codePicker(_ title: String, choices: [String], value: UInt8, offset: UInt8 = 0,
                            change: @escaping (UInt8) -> Void) -> some View {
        settingPicker(title, value: value, change: change) {
            ForEach(choices.indices, id: \.self) { index in
                Text(choices[index]).tag(UInt8(index) + offset)
            }
        }
    }

    private func settingPicker<Value: Hashable, Options: View>(
        _ title: String, value: Value, change: @escaping (Value) -> Void, @ViewBuilder options: () -> Options
    ) -> some View {
        HStack(spacing: 10) {
            Text(title).accessibilityHidden(true)
            Spacer(minLength: 0)
            Picker(title, selection: Binding(get: { value }, set: change), content: options)
                .labelsHidden()
                .frame(maxWidth: 205, alignment: .trailing)
        }
        .font(.system(size: 12))
    }

    private func valueSlider(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>,
                             signed: Bool = false, labelWidth: CGFloat? = nil,
                             commit: ((Int) -> Void)? = nil) -> some View {
        HStack(spacing: 9) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .frame(width: labelWidth, alignment: .leading)
                .accessibilityHidden(true)
            Slider(value: value, in: range, step: 1, onEditingChanged: { editing in
                if !editing { commit?(Int(value.wrappedValue)) }
            }).accessibilityLabel(title)
            Text(signed ? String(format: "%+d", Int(value.wrappedValue)) : String(Int(value.wrappedValue)))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(palette.muted)
                .frame(width: 23, alignment: .trailing)
                .accessibilityHidden(true)
        }
    }

    private func restoreLiveSliders() {
        if let volume = state.volume { draft.volume = Double(volume) }
        if let noise = state.noise { draft.ambient = Double(noise.level) }
    }

    private func batterySymbol(_ battery: Battery) -> String {
        if battery.charging { return "battery.100.bolt" }
        switch battery.level {
        case 0...12: return "battery.0"
        case 13...37: return "battery.25"
        case 38...62: return "battery.50"
        case 63...87: return "battery.75"
        default: return "battery.100"
        }
    }
}
