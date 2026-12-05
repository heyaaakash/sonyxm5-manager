import Foundation

// See Docs/RESEARCH.md for wire format and capture provenance.
struct MDRFrame: Equatable {
    static let ack: UInt8 = 0x01
    static let settings: UInt8 = 0x0c
    static let extended: UInt8 = 0x0e

    let kind: UInt8
    let sequence: UInt8
    let payload: [UInt8]

    func encoded() -> [UInt8] {
        let size = UInt32(payload.count)
        var body: [UInt8] = [kind, sequence]
        for shift in [24, 16, 8, 0] {
            body.append(UInt8(truncatingIfNeeded: size >> shift))
        }
        body += payload
        body.append(body.reduce(0, &+))
        var wire: [UInt8] = [0x3e]
        for byte in body {
            if (0x3c...0x3e).contains(byte) { wire.append(contentsOf: [0x3d, byte & 0xef]) }
            else { wire.append(byte) }
        }
        wire.append(0x3c)
        return wire
    }
}

struct MDRStream {
    private var body: [UInt8] = []
    private var reading = false
    private var escaping = false
    private(set) var rejected = 0

    mutating func read(_ bytes: [UInt8]) -> [MDRFrame] {
        var frames: [MDRFrame] = []
        for byte in bytes {
            if byte == 0x3e {
                if reading { rejected += 1 }
                reset(reading: true)
            } else if reading {
                switch byte {
                case 0x3c:
                    if !escaping, let frame = decode() { frames.append(frame) }
                    else { rejected += 1 }
                    reset()
                case 0x3d where !escaping:
                    escaping = true
                default:
                    if body.count >= 4103 || (escaping && !(0x2c...0x2e).contains(byte)) {
                        rejected += 1
                        reset()
                    } else {
                        body.append(escaping ? byte | 0x10 : byte)
                        escaping = false
                    }
                }
            }
        }
        return frames
    }

    private mutating func reset(reading: Bool = false) {
        body.removeAll(keepingCapacity: true)
        self.reading = reading
        escaping = false
    }

    private func decode() -> MDRFrame? {
        guard body.count >= 7, body[1] < 2, body.dropLast().reduce(0, &+) == body.last else { return nil }
        let length = body[2..<6].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        guard length == body.count - 7 else { return nil }
        return MDRFrame(kind: body[0], sequence: body[1], payload: Array(body[6..<(body.count - 1)]))
    }
}
