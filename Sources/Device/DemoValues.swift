struct DemoValues {
    private let demoHosts = ["00:00:00:00:00:01", "00:00:00:00:00:02"]
    private var activeHost: UInt8 = 1
    private var voiceGuidance: UInt8 = 0
    private var values: [[UInt8]: [UInt8]] = [
        [0x04, 2]: [0x05, 2, 5, 50, 46, 52, 46, 49],
        [0x22, 0]: [0x23, 0, 78, 0],
        [0x12, 2]: [0x13, 2, 2],
        [0x66, 0x17]: [0x67, 0x17, 1, 1, 0, 0, 12],
        [0x56, 0]: [0x57, 0, 0xa0, 6, 12, 11, 10, 10, 11, 10],
        [0xf6, 0x0c]: [0xf7, 0x0c, 1, 1],
        [0xfa, 0x0c]: [0xfb, 0x0c, 0, 1],
        [0xe6, 1]: [0xe7, 1, 1],
        [0xf6, 1]: [0xf7, 1, 0],
        [0x26, 5]: [0x27, 5, 0x10, 0],
        [0x66, 0x30]: [0x67, 0x30, 1],
        [0x06, 0]: [0x07, 0, 4, 0xd1, 1, 0xd2, 1, 0xa1, 1, 0xe3, 1],
        [0xd6, 0xd1]: [0xd7, 0xd1, 0, 0],
        [0xd6, 0xd2]: [0xd7, 0xd2, 0, 0],
        [0xa2, 1]: [0xa3, 1, 0, 1, 0],
        [0xa6, 0x20]: [0xa7, 0x20, 16],
        [0xe6, 2]: [0xe7, 2, 0, 0]
    ]

    mutating func respond(to frame: MDRFrame, sequence: inout UInt8) -> [MDRFrame] {
        guard frame.kind != MDRFrame.ack else { return [] }
        var replies = [MDRFrame(kind: MDRFrame.ack, sequence: frame.sequence ^ 1, payload: [])]
        let p = frame.payload
        let response: [UInt8]?
        if p == [0, 0], frame.kind == MDRFrame.settings {
            response = [1, 0, 3, 0, 0x20, 0x16, 0, 0]
        } else if frame.kind == MDRFrame.extended {
            switch p.prefix(2) {
            case [0x06, 0]: response = [0x07, 0, 3, 0x30, 1, 0x31, 1, 0x44, 1]
            case [0x46, 2]: response = [0x47, 2, voiceGuidance, 1]
            case [0x48, 2] where p.count == 4 && p[3] == 1:
                voiceGuidance = p[2]
                response = nil
            case [0x36, 0]:
                var list: [UInt8] = [0x37, 0, 2]
                for (index, address) in demoHosts.enumerated() {
                    let label = Array((index == 0 ? "Demo Mac" : "Demo Phone").utf8)
                    list += Array(address.utf8) + [UInt8(index + 1), UInt8(label.count)] + label
                }
                response = list + [activeHost]
            case [0x3c, 1]:
                let address = String(decoding: p.dropFirst(2), as: UTF8.self)
                if let index = demoHosts.firstIndex(of: address) {
                    activeHost = UInt8(index + 1)
                    response = [0x3d, 1, 0] + Array(address.utf8)
                } else {
                    response = nil
                }
            default: response = nil
            }
        } else if p.count == 3, p[0] == 0xd0 {
            let subject = Array((p[1] == 0xd1 ? "MULTIPOINT_SETTING" : "TOUCH_PANEL_SETTING").utf8)
            response = [0xd1, p[1], 0, 1, UInt8(subject.count)] + subject + [0]
        } else if p.count == 2 {
            response = values[p]
        } else if p.count >= 3 {
            let opcode = p[0]
            let query = [opcode - 2, p[1]]
            if opcode == 0xa4, p.count == 4 {
                if p[3] == 7 { values[query]?[3] = 1 }
                else if p[3] == 1 { values[query]?[3] = 2 }
            } else if opcode == 0x58, p.count == 4 {
                values[query]?[2] = p[2]
            } else if values[query] != nil {
                values[query] = [opcode - 1] + Array(p.dropFirst())
            }
            response = nil
        } else {
            response = nil
        }
        if let response {
            replies.append(MDRFrame(kind: frame.kind, sequence: sequence, payload: response))
            sequence ^= 1
        }
        return replies
    }
}
