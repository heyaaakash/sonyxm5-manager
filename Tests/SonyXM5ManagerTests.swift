import Foundation
import Testing
@testable import SonyXM5Manager

struct SonyXM5ManagerTests {
    @Test func testCapturedXM5Commands() {
        #expect(command([0, 0]).encoded() == [0x3e, 0x0c, 0, 0, 0, 0, 2, 0, 0, 0x0e, 0x3c])
        #expect(command(Feature.battery.query(in: DeviceState())!).encoded() == [0x3e, 0x0c, 0, 0, 0, 0, 2, 0x22, 0, 0x30, 0x3c])
        #expect(command(Feature.noise.query(in: DeviceState())!, sequence: 1).encoded() == [0x3e, 0x0c, 1, 0, 0, 0, 2, 0x66, 0x17, 0x8c, 0x3c])
    }

    @Test func testSplitEscapesAndCorruptFramesRecover() {
        let frame = command([0x3c, 0x3d, 0x3e], sequence: 1)
        let wire = frame.encoded()
        for split in 0..<wire.count {
            var stream = MDRStream()
            #expect(stream.read(Array(wire.prefix(split))) == [])
            #expect(stream.read(Array(wire.dropFirst(split))) == [frame])
        }

        var reader = MDRStream()
        var corrupt = wire
        corrupt[1] = 3
        let malformedLength = [UInt8](arrayLiteral: 0x3e, 0x0c, 0, 0, 0, 0, 1, 0x0d, 0x3c)
        let invalidEscape = [UInt8](arrayLiteral: 0x3e, 0x3d, 0x00, 0x3c)
        let oversized = [UInt8(0x3e)] + Array(repeating: UInt8(0), count: 4200)
        #expect(reader.read([0x10] + corrupt + malformedLength + invalidEscape + oversized + wire + wire) == [frame, frame])
        #expect(reader.rejected == 4)
    }

    @Test func testNegotiatesBeforeProbingAndUsesNextAckSequence() {
        var session = MDRSession()
        #expect(session.start(at: 0) == [command([0, 0])])
        #expect(session.receive(ack(0).encoded(), at: 0.1) == [])
        #expect(session.busy)
        #expect(session.receive(ack(1).encoded(), at: 0.25) == [])
        #expect(!session.ready)
        let ready = command([1, 0, 3, 0, 0x20, 0x16, 0, 0], sequence: 1)
        #expect(session.receive(ready.encoded(), at: 0.5) == [ack(0), command(Feature.firmware.query(in: DeviceState())!, sequence: 1)])
        #expect(session.ready)
        #expect(session.receive(ready.encoded(), at: 0.6) == [ack(0)])
    }

    @Test func testRejectsLegacyHandshakeAndOtherModels() {
        var session = MDRSession()
        _ = session.start(at: 0)
        #expect(session.receive(command([1, 0, 0, 0]).encoded(), at: 0.1) == [ack(1)])
        #expect(!session.ready)
        #expect(session.error != nil)
        #expect(XM5.recognizes("wh-1000xm5"))
        #expect(XM5.recognizes("WH-1000XM5SA"))
        #expect(!XM5.recognizes("WF-1000XM5"))
        #expect(!XM5.recognizes("WH-1000XM6"))
        #expect(!XM5.recognizes("WH-1000XM50"))
    }

    @Test func testRetriesReadWithSameSequenceAndStopsAfterDeadline() {
        var session = MDRSession()
        let start = session.start(at: 0)
        #expect(session.tick(at: 1) == [])
        #expect(session.tick(at: 1.5) == start)
        #expect(session.tick(at: 3) == [])
        #expect(session.error != nil)
    }

    @Test func testCapturesDecodeAndUnansweredFeaturesStayUnavailable() {
        var state = DeviceState()
        #expect(state.apply([0x05, 2, 5, 50, 46, 52, 46, 49]) == .firmware)
        #expect(state.firmware == "2.4.1")
        #expect(state.apply([0x23, 0, 33, 0]) == .battery)
        #expect(state.battery == Battery(level: 33, charging: false))
        #expect(state.apply([0x67, 0x17, 1, 1, 1, 0, 20]) == .noise)
        #expect(state.noise == NoiseControl(mode: .ambient, level: 20, focus: false))
        #expect(state.apply([0x57, 0, 0, 6, 10, 10, 10, 10, 10, 10]) == .equalizer)
        #expect(state.equalizer?.levels == [0, 0, 0, 0, 0, 0])
        #expect(state.apply([0x23, 0, 255, 0]) == nil)
        #expect(state.apply([0x05, 2, 8, 49]) == nil)
        #expect(state.apply([0xe7, 1, 2]) == nil)
        #expect(Change.dsee(true).command(against: state) == nil)
        #expect(Change.bands([0, 20, 0, 0, 0, 0]).command(against: state) == nil)
        #expect(Change.bands([-10, -4, 0, 2, 3, 10]).command(against: state) == [0x58, 0, 0xa0, 6, 0, 6, 10, 12, 13, 20])
    }

    @Test func testSettingCompletesOnlyAfterMatchingReadback() {
        var session = MDRSession()
        var fixture = DemoValues()
        var inboundSequence: UInt8 = 0
        let start = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &inboundSequence, requests: start)
        #expect(!session.busy)
        #expect(session.state.speakToChat == false)
        let set = session.set(.speakToChat(true), at: 2)
        #expect(set.map(\.payload) == [[0xf8, 0x0c, 0, 1]])
        let transportAck = fixture.respond(to: set[0], sequence: &inboundSequence)[0]
        let verification = session.receive(transportAck.encoded(), at: 2.1)
        #expect(verification.map(\.payload) == [[0xf6, 0x0c]])
        #expect(session.busy)
        #expect(session.state.speakToChat == false)
        drive(&session, fixture: &fixture, sequence: &inboundSequence, requests: verification)
        #expect(!session.busy)
        #expect(session.state.speakToChat == true)
        #expect(session.notice == "Confirmed by headset")
    }

    @Test func testWriteIsNotRetriedWhenAckIsMissing() {
        var session = MDRSession()
        var fixture = DemoValues()
        var sequence: UInt8 = 0
        let start = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &sequence, requests: start)
        #expect(session.set(.dsee(false), at: 2).map(\.payload) == [[0xe8, 1, 0]])
        #expect(session.tick(at: 4) == [])
        #expect(session.state.dsee == true)
        #expect(session.error != nil)
    }

    @Test func testReadbackFailureDoesNotPublishRequestedValue() {
        var session = MDRSession()
        var fixture = DemoValues()
        var sequence: UInt8 = 0
        let start = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &sequence, requests: start)
        let set = session.set(.dsee(false), at: 2)
        #expect(set.count == 1)
        let read = session.receive(ack(set[0].sequence ^ 1).encoded(), at: 2.1)
        drive(&session, fixture: &fixture, sequence: &sequence, requests: read, at: 2.2)
        #expect(session.busy)
        #expect(session.tick(at: 7) == [])
        #expect(session.state.dsee == true)
        #expect(session.notice == "The headset did not confirm the change.")
    }

    @Test func testExtendedHostListBoundsAndPrivacy() throws {
        var state = DeviceState()
        let address = Array("01:23:45:67:89:AB".utf8)
        let payload = [UInt8](arrayLiteral: 0x37, 0, 1) + address + [1, 3] + Array("Mac".utf8) + [1]
        state.applyHosts(Array(payload.dropLast()), type: 0)
        #expect(state.hosts == nil)
        state.applyHosts(payload, type: 0)
        #expect(state.hosts?.first?.name == "Mac")
        #expect(state.hosts?.first?.playing == true)
        let json = String(decoding: try JSONEncoder().encode(state), as: UTF8.self)
        #expect(!json.contains("01:23:45"))
        #expect(!json.contains("Mac"))
    }

    @Test func testTouchLockUsesItsAdvertisedSlotAndReadsBack() throws {
        var session = MDRSession()
        var headset = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &headset, sequence: &inbound, requests: initial)
        #expect(session.state.multipointSlot == 0xd1)
        #expect(session.state.touchPanelSlot == 0xd2)
        #expect(session.state.touchPanelEnabled == true)
        let update = session.set(.touchPanel(false), at: 2)
        #expect(update.map(\.payload) == [[0xd8, 0xd2, 0, 1]])
        let write = try #require(update.first)
        let replies = headset.respond(to: write, sequence: &inbound)
        let ack = try #require(replies.first)
        let readback = session.receive(ack.encoded(), at: 2.1)
        #expect(readback.map(\.payload) == [[0xd6, 0xd2]])
        #expect(session.state.touchPanelEnabled == true)
        drive(&session, fixture: &headset, sequence: &inbound, requests: readback, at: 2.2)
        #expect(session.state.touchPanelEnabled == false)
        #expect(session.notice == "Confirmed by headset")
        #expect(session.state.multipointEnabled == true)
    }

    @Test func testTouchLockConfirmsOnlyMatchingDeviceAlert() throws {
        var session = MDRSession()
        var fixture = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &inbound, requests: initial)
        let write = try #require(session.set(.touchPanel(false), at: 2).first)
        let read = try #require(session.receive(ack(write.sequence ^ 1).encoded(), at: 2.1).first)
        let unrelated = command([0x99, 0, 0x07, 1], sequence: inbound)
        #expect(session.receive(unrelated.encoded(), at: 2.2) == [ack(inbound ^ 1)])
        let alert = command([0x99, 0, 0x0a, 1], sequence: inbound ^ 1)
        #expect(session.receive(alert.encoded(), at: 2.3) == [ack(inbound)])
        let confirmation = try #require(session.receive(ack(read.sequence ^ 1).encoded(), at: 2.4).first)
        #expect(confirmation.payload == [0x98, 0, 0x0a, 1])
        let next = session.receive(ack(confirmation.sequence ^ 1).encoded(), at: 2.5)
        #expect(next.map(\.payload) == [[0xd6, 0xd2]])
    }

    @Test func testMultipointEnableUsesDifferentSlotFromTouchAndMatchesReconnectAlerts() throws {
        var session = MDRSession()
        var fixture = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &inbound, requests: initial)
        let disable = Change.multipoint(false)
        #expect(disable.acceptsAlert(7))
        #expect(!disable.acceptsAlert(0x0a))
        #expect(Change.multipoint(true).acceptsAlert(0x70))
        let write = try #require(session.set(disable, at: 2).first)
        #expect(write.payload == [0xd8, 0xd1, 0, 1])
        drive(&session, fixture: &fixture, sequence: &inbound, requests: [write], at: 2.1)
        #expect(session.state.multipointEnabled == false)
        #expect(session.state.touchPanelEnabled == true)
    }

    @Test func testMultipointUsesConnectedAddressesAndAwaitsResult() throws {
        var session = MDRSession()
        var headset = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &headset, sequence: &inbound, requests: initial)
        let target = try #require(session.state.hosts?.first(where: { !$0.playing }))
        #expect(session.set(.playbackSource("00:00:00:00:00:ff"), at: 2).isEmpty)
        let request = try #require(session.set(.playbackSource(target.address), at: 2).first)
        #expect(request.kind == MDRFrame.extended)
        #expect(request.payload == [0x3c, 1] + Array(target.address.utf8))
        let hostQuery = session.receive(ack(request.sequence ^ 1).encoded(), at: 2.1)
        #expect(hostQuery.map(\.payload) == [[0x36, 0]])
        #expect(session.notice == nil)
        #expect(!Change.playbackSource(target.address).matches(session.state))
        let refusal = MDRFrame(kind: MDRFrame.extended, sequence: inbound,
                               payload: [0x3d, 1, 2] + Array(target.address.utf8))
        _ = session.receive(refusal.encoded(), at: 2.2)
        #expect(!Change.playbackSource(target.address).matches(session.state))
        #expect(session.notice == "The headset is handling a call.")
    }

    @Test func testSuccessfulSourceSwitchUpdatesPlaybackAndKeepsAddressesPrivate() throws {
        var session = MDRSession()
        var headset = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &headset, sequence: &inbound, requests: initial)
        let target = try #require(session.state.hosts?.first(where: { !$0.playing }))
        let request = session.set(.playbackSource(target.address), at: 2)
        drive(&session, fixture: &headset, sequence: &inbound, requests: request, at: 2.1)
        #expect(Change.playbackSource(target.address).matches(session.state))
        #expect(session.notice == "Confirmed by headset")
        let json = String(decoding: try JSONEncoder().encode(target), as: UTF8.self)
        #expect(!json.contains(target.address))
    }

    @Test func testHeadphoneVolumeRequiresCapabilityAndRejectsOutOfRangeWrites() {
        var state = DeviceState()
        #expect(state.apply([0xa7, 0x20, 10]) == nil)
        state.volumeSupported = true
        #expect(state.apply([0xa7, 0x20, 10]) == .volume)
        #expect(Change.volume(9).command(against: state) == [0xa8, 0x20, 9])
        #expect(Change.volume(31).command(against: state) == nil)
    }

    @Test func testVoiceGuidancePreservesLanguageForLanguageBearingWrites() throws {
        var session = MDRSession()
        var fixture = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &inbound, requests: initial)
        #expect(session.state.voiceGuidance == true)
        let write = try #require(session.set(.voiceGuidance(false), at: 2).first)
        #expect(write.kind == MDRFrame.extended)
        #expect(write.payload == [0x48, 2, 1, 1])
        drive(&session, fixture: &fixture, sequence: &inbound, requests: [write], at: 2.1)
        #expect(session.state.voiceGuidance == false)
        #expect(session.notice == "Confirmed by headset")
    }

    @Test func testConnectionPriorityUsesAdvertisedTypeAndSpecificAlerts() throws {
        var session = MDRSession()
        var fixture = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &inbound, requests: initial)
        #expect(session.state.connectionPriority == .soundQuality)
        let change = Change.connectionPriority(.stableConnection)
        #expect(change.acceptsAlert(0))
        #expect(!change.acceptsAlert(0x1c))
        #expect(!change.acceptsAlert(7))
        let write = try #require(session.set(change, at: 2).first)
        #expect(write.payload == [0xe8, 2, 1])
        drive(&session, fixture: &fixture, sequence: &inbound, requests: [write], at: 2.1)
        #expect(session.state.connectionPriority == .stableConnection)
        #expect(session.state.dsee == true)
    }

    @Test func testTrackCommandsAreSingleShotAndCallsDisableMediaControls() throws {
        var session = MDRSession()
        var fixture = DemoValues()
        var inbound: UInt8 = 0
        let initial = session.start(at: 0)
        drive(&session, fixture: &fixture, sequence: &inbound, requests: initial)
        #expect(session.state.playingMedia == true)
        let pause = session.set(.playingMedia(false), at: 2)
        #expect(pause.map(\.payload) == [[0xa4, 1, 0, 1]])
        drive(&session, fixture: &fixture, sequence: &inbound, requests: pause, at: 2.1)
        #expect(session.state.playingMedia == false)
        let skip = try #require(session.skip(.next, at: 3).first)
        #expect(skip.payload == [0xa4, 1, 0, 2])
        drive(&session, fixture: &fixture, sequence: &inbound, requests: [skip], at: 3.1)
        #expect(session.notice == "Headset acknowledged the track command")
        let call = command([0xa5, 1, 0, 1, 1], sequence: inbound)
        _ = session.receive(call.encoded(), at: 4)
        #expect(session.state.playingMedia == nil)
        #expect(session.skip(.previous, at: 4.1).isEmpty)
    }

    private func drive(_ session: inout MDRSession, fixture: inout DemoValues, sequence: inout UInt8,
                       requests: [MDRFrame], at now: TimeInterval = 1) {
        var pending = requests
        while !pending.isEmpty {
            for reply in fixture.respond(to: pending.removeFirst(), sequence: &sequence) {
                pending += session.receive(reply.encoded(), at: now)
            }
        }
    }

    private func command(_ payload: [UInt8], sequence: UInt8 = 0) -> MDRFrame {
        MDRFrame(kind: MDRFrame.settings, sequence: sequence, payload: payload)
    }

    private func ack(_ sequence: UInt8) -> MDRFrame {
        MDRFrame(kind: MDRFrame.ack, sequence: sequence, payload: [])
    }
}
