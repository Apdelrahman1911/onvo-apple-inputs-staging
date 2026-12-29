import XCTest
@testable import OnvoPlay

final class RoomConnectionTests: XCTestCase {
    // MARK: Frames

    func testPassesEverythingOnInOrder() async throws {
        let seat = try await Seat()
        for frame in [
            #"{"type":"event","from":"a","name":"play","data":{"b":1.0,"a":2},"private":true}"#,
            #"{"type":"signal","from":"a","name":"sync.pose","data":[1e2]}"#,
            #"{"type":"signals","items":[{"type":"signal","from":"a","name":"x","data":1},{"type":"signal","from":"b","name":"y","data":null}]}"#,
            #"{"type":"chat","id":"1","from":"a","text":"hi é","channel":"room"}"#,
            #"{"type":"chat","id":"2","from":"a","text":"team","channel":"group"}"#,
            #"{"type":"chat","id":"3","from":"a","text":"you","channel":"direct","to":"b"}"#,
            #"{"type":"chat","id":"4","from":"b","text":"yes","channel":"room","reply":"1"}"#,
            #"{"type":"reaction","message":"1","from":"b","emoji":"🔥","channel":"room"}"#,
            #"{"type":"reaction","message":"3","from":"a","emoji":null,"channel":"direct","to":"b"}"#,
            #"{"type":"data","collection":"coats","key":"red","revision":null}"#,
            #"{"type":"release","version":5,"reloadAt":1798149453637}"#,
            #"{"type":"release","version":6,"reloadAt":null}"#,
            #"{"type":"from-the-future","x":1}"#,
            #"{"type":"requests","requests":[{"id":"r","member":"m","country":null,"guest":true,"spectator":false,"expiresAt":5}]}"#,
        ] { seat.socket.receive(frame) }
        await eventually { seat.log.events.count == 14 }
        XCTAssertEqual(Array(seat.log.events.dropLast()), [
            .event(from: "a", name: "play", data: RawJSON(trusted: #"{"b":1.0,"a":2}"#), isPrivate: true),
            .signal(from: "a", name: "sync.pose", data: RawJSON(trusted: "[1e2]")),
            .signal(from: "a", name: "x", data: RawJSON(1)),
            .signal(from: "b", name: "y", data: .null),
            .chat(RoomChatMessage(id: "1", from: "a", text: "hi é", target: .room)),
            .chat(RoomChatMessage(id: "2", from: "a", text: "team", target: .group)),
            .chat(RoomChatMessage(id: "3", from: "a", text: "you", target: .direct("b"))),
            .chat(RoomChatMessage(id: "4", from: "b", text: "yes", target: .room, reply: "1")),
            .reaction(RoomChatReaction(message: "1", from: "b", emoji: "🔥", target: .room)),
            .reaction(RoomChatReaction(message: "3", from: "a", emoji: nil, target: .direct("b"))),
            .data(RoomDataChange(collection: "coats", key: "red", revision: nil)),
            .release(ReleaseNotice(version: 5, reloadAt: 1_798_149_453_637)),
            .release(ReleaseNotice(version: 6)),
        ])
        XCTAssertEqual(seat.log.snapshots.last?.requests, [RoomJoinRequest(id: "r", member: "m", guest: true, expiresAt: 5)])
    }

    func testARoomFrameReplacesTheRoomAndKeepsTheSeat() async throws {
        let seat = try await Seat()
        seat.socket.receive(#"{"type":"room","room":\#(Sample.room(#","hostReturnAt":99,"banned":["x"]"#, me: #","permissions":["mute","fly"]"#))}"#
            .replacingOccurrences(of: #""version":7"#, with: #""version":8"#))
        await eventually { seat.log.events.count == 1 }
        let room = await seat.room.snapshot()
        XCTAssertEqual(room.version, 8)
        XCTAssertEqual(room.selfID, Sample.me)
        XCTAssertEqual(room.hostReturnAt, 99)
        XCTAssertEqual(room.banned, ["x"])
        XCTAssertEqual(room.members.count, 2)
        XCTAssertEqual(room.collections, [RoomCollection(name: "coats", write: .player), RoomCollection(name: "plans", write: .group)])
        XCTAssertEqual(room.rates?.roomHz, 240)
        XCTAssertEqual(room.policy?.audioBitrate, 64_000)
        XCTAssertEqual(room.voiceRevision, 3)
        XCTAssertEqual(seat.log.snapshots, [room])
    }

    func testReadsBinaryMovement() async throws {
        let seat = try await Seat(ticket: Sample.ticket("t", #","motion":1"#))
        let header = Array(#"["move","22222222222222222222",true,{"x":0}]"#.utf8)
        seat.socket.receive([0x80, UInt8(header.count), 0] + header + [0, 0, 0xC0, 0x3F])
        await eventually { !seat.log.events.isEmpty }
        XCTAssertEqual(seat.log.events, [.signal(from: Sample.other, name: "move", data: RawJSON(trusted: #"{"x":1.5}"#))])
        seat.socket.receive([0x3F])
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "bad_motion")
        XCTAssertEqual(seat.socket.closed?.code, 4000)
    }

    func testABrokenFrameEndsTheRoom() async throws {
        for frame in ["{", "[]", #"{"type":"room","room":{}}"#] {
            let seat = try await Seat()
            seat.socket.receive(frame)
            await eventually { seat.log.ended }
            XCTAssertEqual(seat.log.snapshots.last?.reason, "bad_frame")
            XCTAssertEqual(seat.socket.closed?.reason, "bad_frame")
        }
        let seat = try await Seat()
        seat.socket.receive([1])
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "bad_frame", "Binary frames were not agreed on")
    }

    // MARK: Commands

    func testCommandsLookLikeThoseOfTheJavaScriptSDK() async throws {
        let seat = try await Seat(room: Sample.room(audience: #","scope":"\#(Sample.scope)""#))
        let member = Sample.other
        let commands: [(@Sendable (RoomConnection) async throws -> Void, String)] = [
            ({ try await $0.perform(.ready(true)) }, #""type":"ready","value":true"#),
            ({ try await $0.perform(.lock(false)) }, #""type":"lock","value":false"#),
            ({ try await $0.perform(.listed(true)) }, #""type":"listed","value":true"#),
            ({ try await $0.perform(.approval(true)) }, #""type":"approval","value":true"#),
            ({ try await $0.perform(.countries(["DE", "EG"])) }, #""type":"countries","countries":["DE","EG"]"#),
            ({ try await $0.perform(.decide(request: "r", approve: false)) }, #""type":"decide","request":"r","value":false"#),
            ({ try await $0.perform(.role(member: member, "medic")) }, #""type":"role","member":"\#(member)","role":"medic""#),
            ({ try await $0.perform(.role(member: member, nil)) }, #""type":"role","member":"\#(member)","role":null"#),
            ({ try await $0.perform(.mute(member: member, true, nil)) }, #""type":"mute","member":"\#(member)","value":true"#),
            ({ try await $0.perform(.mute(member: member, true, .voice)) }, #""type":"mute","member":"\#(member)","value":true,"medium":"voice""#),
            ({ try await $0.perform(.moderator(member: member, true, [.kick, .ban])) }, #""type":"moderator","member":"\#(member)","value":true,"permissions":["kick","ban"]"#),
            ({ try await $0.perform(.moderator(member: member, false, nil)) }, #""type":"moderator","member":"\#(member)","value":false"#),
            ({ try await $0.perform(.kick(member: member)) }, #""type":"kick","member":"\#(member)""#),
            ({ try await $0.perform(.ban(member: member)) }, #""type":"ban","member":"\#(member)""#),
            ({ try await $0.perform(.unban(member: member)) }, #""type":"unban","member":"\#(member)""#),
            ({ try await $0.perform(.transfer(member: member)) }, #""type":"transfer","member":"\#(member)""#),
            ({ try await $0.perform(.chatEnabled(false)) }, #""type":"chatPolicy","value":false"#),
            ({ try await $0.perform(.voiceEnabled(true)) }, #""type":"voicePolicy","value":true"#),
            ({ try await $0.perform(.assign(member: member, group: nil)) }, #""type":"assign","member":"\#(member)","group":null"#),
            ({ try await $0.perform(.assign(member: member, group: "red")) }, #""type":"assign","member":"\#(member)","group":"red""#),
            ({ try await $0.perform(.selectVoice(.group)) }, #""type":"selectVoice","channel":"group""#),
            ({ try await $0.perform(.end) }, #""type":"end""#),
            ({ try await $0.chat("hi \"you\"", to: .room) }, #""type":"chat","text":"hi \"you\"","channel":"room""#),
            ({ try await $0.chat("hi", to: .group) }, #""type":"chat","text":"hi","channel":"group","scope":"\#(Sample.scope)""#),
            ({ try await $0.chat("hi", to: .direct(member)) }, #""type":"chat","text":"hi","channel":"direct","to":"\#(member)""#),
            ({ try await $0.chat("yes", to: .room, reply: "ab") }, #""type":"chat","text":"yes","channel":"room","reply":"ab""#),
            ({ try await $0.react("🔥", to: "ab", in: .group) }, #""type":"react","message":"ab","emoji":"🔥","channel":"group","scope":"\#(Sample.scope)""#),
            ({ try await $0.react(nil, to: "ab", in: .room) }, #""type":"react","message":"ab","emoji":null,"channel":"room""#),
            ({ try await $0.send("play", RawJSON(trusted: #"{"z":1.0,"a":2}"#), to: nil) }, #""type":"event","name":"play","data":{"z":1.0,"a":2}"#),
            ({ try await $0.send("play", .null, to: member) }, #""type":"event","name":"play","data":null,"to":"\#(member)""#),
            ({ try await $0.send("play", .null, to: "@group") }, #""type":"event","name":"play","data":null,"to":"@group:\#(Sample.scope)""#),
            ({ try await $0.setState(RawJSON(1), expecting: nil) }, #""type":"state","state":1,"expectedVersion":7"#),
            ({ try await $0.setState(RawJSON(1), expecting: 3) }, #""type":"state","state":1,"expectedVersion":3"#),
        ]
        for (number, (command, expected)) in commands.enumerated() {
            _ = try await seat.answered(command)
            XCTAssertEqual(seat.socket.sent.last, .text(#"{"v":1,"id":"\#(number + 1)",\#(expected)}"#))
        }
        let channels = RoomChannels(groups: [RoomGroup(id: "red", label: "Red")], chat: .both, voice: .choice, direct: false, range: 12)
        let (sent, _) = try await seat.answered { try await $0.perform(.channels(channels)) }
        XCTAssertEqual(try sent["channels"]?.raw.decoded(as: RoomChannels.self), channels)
    }

    func testARefusalKeepsItsWord() async throws {
        let seat = try await Seat()
        await assertThrows(PlayError("host_only")) { try await seat.answered(error: "host_only") { try await $0.perform(.lock(true)) } }
        let status = await seat.status()
        XCTAssertEqual(status, .connected)
    }

    func testChecksInputBeforeSending() async throws {
        let seat = try await Seat()
        let room = seat.room
        for name in ["", "1a", "a b", "é", String(repeating: "a", count: 65)] {
            await assertCode("invalid_event") { try await room.send(name, .null, to: nil) }
            await assertCode("invalid_event") { try await room.signal(name, .null, toGroup: false) }
        }
        await assertCode("invalid_event") { try await room.send("a", .null, to: "") }
        await assertCode("invalid_event") { try await room.send("a", .null, to: String(repeating: "a", count: 65)) }
        await assertCode("group_changed") { try await room.send("a", .null, to: "@group") }
        await assertCode("invalid_chat") { try await room.chat(" \n\t", to: .room) }
        await assertCode("invalid_chat") { try await room.chat(String(repeating: "😀", count: 251), to: .room) }
        await assertCode("too_large") { try await room.send("a", RawJSON(String(repeating: "a", count: 16_384)), to: nil) }
        await assertCode("too_large") { try await room.signal("a", RawJSON(String(repeating: "é", count: 1100)), toGroup: false) }
        await assertCode("validation_failed") { try await room.documents(in: "Coats") }
        XCTAssertEqual(seat.socket.commands, [])
    }

    func testAnUnansweredCommandTimesOut() async throws {
        let seat = try await Seat()
        let command = Task { try await seat.room.perform(.ready(true)) }
        await seat.time.fire(.seconds(5))
        await assertCode("ack_timeout") { try await command.value }
        // An answer that comes too late changes nothing.
        seat.socket.acknowledge(seat.socket.commands[0])
        _ = try await seat.answered { try await $0.perform(.ready(false)) }
    }

    func testTooManyOpenCommandsOrBytesPushBack() async throws {
        let seat = try await Seat()
        let commands = (0..<64).map { _ in Task { try await seat.room.perform(.ready(true)) } }
        await eventually { seat.socket.commands.count == 64 }
        await assertCode("backpressure") { try await seat.room.perform(.ready(true)) }
        seat.socket.commands.forEach { seat.socket.acknowledge($0) }
        for command in commands { try await command.value }
        XCTAssertEqual(Set(seat.socket.commands.compactMap { $0["id"]?.string }).count, 64)

        seat.socket.bufferedBytes = 128 * 1024 + 1
        await assertCode("backpressure") { try await seat.room.perform(.ready(true)) }
        seat.socket.bufferedBytes = 128 * 1024
        _ = try await seat.answered { try await $0.perform(.ready(true)) }
    }

    func testVoiceAccess() async throws {
        let seat = try await Seat()
        let access = Task { try await seat.room.voiceAccess() }
        await eventually { seat.socket.commands.count == 1 }
        XCTAssertEqual(seat.socket.commands[0]["type"]?.string, "voice")
        seat.socket.receive(#"{"type":"ack","id":"1","access":{"url":"wss://media.invalid","token":"t","revision":2,"publish":true}}"#)
        let grant = try await access.value
        XCTAssertEqual(grant.revision, 2)
        XCTAssertNil(grant.audioBitrate)
        await assertCode("voice_unavailable") { try await seat.answered { try await $0.voiceAccess() } }
    }

    // MARK: Signals

    private func texts(_ socket: ScriptedSocket) -> [String] {
        socket.sent.dropFirst().compactMap { if case .text(let text) = $0 { text } else { nil } }
    }

    func testSignalsTravelAsJSONWithoutMotion() async throws {
        let seat = try await Seat(room: Sample.room(audience: #","scope":"\#(Sample.scope)""#))
        let data = RawJSON(trusted: #"{"y":0.1,"x":1}"#)
        let sent = [try await seat.room.signal("pose", data, toGroup: false), try await seat.room.signal("pose", data, toGroup: true)]
        XCTAssertEqual(sent, [true, true])
        XCTAssertEqual(texts(seat.socket), [
            #"{"v":1,"type":"signal","name":"pose","data":{"y":0.1,"x":1}}"#,
            #"{"v":1,"type":"signal","name":"pose","data":{"y":0.1,"x":1},"scope":"\#(Sample.scope)"}"#,
        ])
    }

    func testMovementIsBinaryAndPaced() async throws {
        let seat = try await Seat(ticket: Sample.ticket("t", #","motion":1"#))
        for x in 1...3 { _ = try await seat.room.sync("pose", RawJSON(trusted: #"{"x":\#(x),"on":true}"#), toGroup: false) }
        XCTAssertEqual(seat.socket.sent.count, 2, "The first pose goes out, the others wait")
        // 30 updates a second for each player.
        await seat.time.fire(.milliseconds(34))
        await eventually { seat.socket.sent.count == 3 }
        XCTAssertEqual(seat.socket.sent.last, .binary([0x00, 0x01, 0, 0, 0x40, 0x40]), "Only the latest pose follows")
        XCTAssertFalse(seat.time.timers.contains { $0 < .seconds(1) })
    }

    func testSignalsAreDroppedWhereTheyMakeNoSense() async throws {
        func result(_ welcome: String, toGroup: Bool = false, buffered: Int = 0) async throws -> Bool {
            let seat = try await Seat(room: welcome)
            seat.socket.bufferedBytes = buffered
            let sent = try await seat.room.signal("pose", .null, toGroup: toGroup)
            XCTAssertEqual(seat.socket.sent.count, sent ? 2 : 1)
            return sent
        }
        let plain = Sample.room()
        let outcomes = [
            try await result(plain),
            try await result(plain, buffered: 32_768),
            try await result(plain, buffered: 32_769),
            try await result(plain, toGroup: true),
            try await result(Sample.room(audience: #","rulesOnly":true"#).replacingOccurrences(of: #""rulesOnly":false,"#, with: "")),
            try await result(Sample.room(me: #","spectator":true"#).replacingOccurrences(of: #""spectator":false,"role":null,"ready":false,"muted":false,"textMuted":false,"voiceMuted":false,"permissions":[],"group":null,"moderator":false,"spectator":true"#, with: #""spectator":true"#)),
        ]
        XCTAssertEqual(outcomes, [true, true, false, false, false, false])
    }

    func testAWaitingSignalIsDroppedAfterAGroupChange() async throws {
        let seat = try await Seat(room: Sample.room(audience: #","scope":"\#(Sample.scope)""#))
        for x in 1...2 { _ = try await seat.room.sync("pose", RawJSON(x), toGroup: true) }
        seat.socket.receive(#"{"type":"room","room":\#(Sample.room())}"#)
        await eventually { seat.log.events.count == 1 }
        await seat.time.fire(.milliseconds(34))
        await settle()
        XCTAssertEqual(texts(seat.socket).count, 1)
    }

    // MARK: Documents

    func testRoomDocumentsUseTheGrantOfTheSeat() async throws {
        let seat = try await Seat()
        seat.play.transport.on("coats", .data(#"{"items":[]}"#))
        _ = try await seat.room.documents(in: "coats").list()
        let request = try XCTUnwrap(seat.play.transport.requests.last)
        XCTAssertEqual(request.url.absoluteString, "https://test.invalid/v3/play/test/rooms/\(Sample.roomID)/storage/coats")
        XCTAssertEqual(request.headers["Authorization"], "Bearer grant")
    }

    func testAGroupCollectionBelongsToOneGroup() async throws {
        let seat = try await Seat(room: Sample.room(audience: #","scope":"\#(Sample.scope)""#))
        seat.play.transport.on("plans", .data(#"{"items":[]}"#))
        let plans = try await seat.room.documents(in: "plans")
        _ = try await plans.list()
        XCTAssertEqual(seat.play.transport.requests.last?.url.query, "scope=" + Sample.scope)
        seat.socket.receive(#"{"type":"room","room":\#(Sample.room())}"#)
        await eventually { seat.log.events.count == 1 }
        await assertCode("group_changed") { try await plans.list() }
        XCTAssertEqual(seat.play.transport.requests(to: "plans").count, 1)
        await assertCode("group_changed") { try await seat.room.documents(in: "plans").list() }
    }

    // MARK: The end

    func testLeavingTellsTheRoomFirst() async throws {
        let seat = try await Seat()
        let leaving = Task { await seat.room.leave() }
        await eventually { seat.socket.commands.last?["type"]?.string == "leave" }
        seat.socket.acknowledge(seat.socket.commands.last!)
        await leaving.value
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.map(\.reason), ["left"])
        XCTAssertEqual(seat.log.statuses, [.closed])
        XCTAssertNotNil(seat.socket.closed)
        await seat.room.leave()
        await assertCode("offline") { try await seat.room.perform(.ready(true)) }
        let sent = try await seat.room.signal("pose", .null, toGroup: false)
        XCTAssertFalse(sent)
        await eventually("no timer left") { seat.time.timers.isEmpty }
    }

    func testLeavingDoesNotWaitForeverForASilentRoom() async throws {
        let seat = try await Seat()
        let leaving = Task { await seat.room.leave() }
        await eventually { seat.socket.commands.count == 1 }
        await seat.time.fire(.seconds(5))
        await leaving.value
        let status = await seat.status()
        XCTAssertEqual(status, .closed)
    }

    func testTheRoomCanEndTheSeat() async throws {
        for (code, reason, expected) in [(4001, "kicked", "kicked"), (4002, "ended", "ended"), (4003, "", "denied"), (1000, "bye", "connection_lost")] {
            let seat = try await Seat()
            let open = Task { try await seat.room.perform(.ready(true)) }
            await eventually { seat.socket.commands.count == 1 }
            seat.socket.drop(code: code, reason: reason)
            await assertCode(expected) { try await open.value }
            await eventually { seat.log.ended }
            XCTAssertEqual(seat.log.snapshots.map(\.reason), [expected])
            XCTAssertEqual(seat.play.transport.requests(to: "resume").count, 0)
        }
    }

    func testARoomThatEndsOnRequestNeedsNoAcknowledgement() async throws {
        let seat = try await Seat()
        let ending = Task { try await seat.room.perform(.end) }
        await eventually { seat.socket.commands.count == 1 }
        seat.socket.drop(code: 4002, reason: "ended")
        try await ending.value
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "ended")
    }

    func testAForgottenRoomClosesItsSocket() async throws {
        let play = try Harness()
        var room: RoomConnection? = try await play.join()
        XCTAssertNotNil(room)
        room = nil
        await eventually { play.dialer.sockets[0].closed != nil }
        await eventually("no timer left") { play.time.timers.isEmpty }
    }
}
