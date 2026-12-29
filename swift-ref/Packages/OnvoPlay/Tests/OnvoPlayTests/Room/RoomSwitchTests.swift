import XCTest
@testable import OnvoPlay

/// A room that goes on with another game, and the seat that goes with it.
final class RoomSwitchTests: XCTestCase {
    private static let handoff = #"{"game":"tide","version":9,"generation":1,"token":"seat-token"}"#

    private func seat(_ fields: String = #","generation":0,"voiceInstance":"m1","switchCapacity":8,"creatorHost":true"#) async throws -> Seat {
        let seat = try await Seat(ticket: Sample.ticket("t1", #","handoff":1"#), room: Sample.room(fields))
        seat.play.transport.on("handoff", .data(Self.handoff))
        seat.play.transport.on("resume", .data(Sample.ticket("t2", #","handoff":1"#)))
        seat.play.dialer.on(ScriptedDialer.welcome(Sample.room(#","generation":1"#)))
        return seat
    }

    private func change(_ seat: Seat, _ fields: String = "") async {
        seat.socket.receive(#"{"type":"game_changed","game":"elsewhere","version":1,"generation":1\#(fields)}"#)
        await eventually { seat.log.ended }
    }

    // MARK: Choosing

    func testTheSeatSaysThatItCanMove() async throws {
        let seat = try await seat()
        XCTAssertEqual(seat.socket.sent.first, .text(#"{"v":1,"type":"auth","ticket":"t1","handoff":1}"#))
        let room = await seat.room.snapshot()
        XCTAssertTrue(room.canSwitchGame)
        XCTAssertEqual(room.switchCapacity, 8)
        XCTAssertEqual(room.voiceInstance, "m1")
        XCTAssertEqual(room.hasCreatorHost, true)

        let older = try await self.seat("")
        let known = await older.room.snapshot()
        XCTAssertFalse(known.canSwitchGame, "An older service keeps the game")
    }

    func testTheHostChoosesWithTheGenerationTheySaw() async throws {
        let seat = try await seat(#","generation":4,"switchCapacity":8"#)
        seat.play.transport.on("switch", .data(#"{"game":"tide","version":9,"generation":5}"#))
        try await seat.room.switchGame(to: "tide")
        let request = try XCTUnwrap(seat.play.transport.requests(to: "switch").first)
        XCTAssertEqual(request.url.path, "/v3/play/test/rooms/\(Sample.roomID)/switch")
        XCTAssertEqual(request.body, #"{"game":"tide","generation":4}"#)
        XCTAssertEqual(request.headers["Authorization"], "Bearer grant")
        // Only the socket says that it happened.
        let status = await seat.status()
        XCTAssertEqual(status, .connected)
        for name in ["link_1", "", "Tide"] { await assertCode("invalid_game") { try await seat.room.switchGame(to: name) } }

        seat.play.transport.on("switch", .refusal(409, "game_reconnect_required"))
        await assertCode("game_reconnect_required") { try await seat.room.switchGame(to: "tide") }
        XCTAssertEqual(seat.play.transport.requests(to: "switch").count, 2, "Nothing repeats the choice")
    }

    // MARK: Following

    func testTheSeatMovesWithItsOwnProof() async throws {
        let seat = try await seat()
        await assertCode("offline") { try await seat.room.follow() }
        await change(seat, #","keepVoice":true"#)
        let last = try XCTUnwrap(seat.log.snapshots.last)
        XCTAssertEqual([last.status == .closed, last.reason == "game_changed", last.keepsVoice], [true, true, true])

        let move = try await seat.room.follow()
        // The message on the socket names a game too. It is not the one that counts.
        XCTAssertEqual(move.game, "tide")
        XCTAssertEqual(move.version, 9)
        let room = await move.link.snapshot()
        XCTAssertEqual([room.generation, room.members.count], [1, 2])
        let handoff = seat.play.transport.requests(to: "handoff")[0], resume = seat.play.transport.requests(to: "resume")[0]
        XCTAssertEqual(handoff.url.path, "/v3/play/test/rooms/\(Sample.roomID)/handoff")
        XCTAssertEqual([handoff.headers["Authorization"], handoff.body], ["Bearer grant", "{}"])
        XCTAssertEqual(resume.url.path, "/v3/play/tide/rooms/\(Sample.roomID)/resume")
        XCTAssertEqual(resume.headers["Authorization"], "Bearer seat-token")

        // From here on the seat lives on its new proof.
        seat.play.transport.on("people", .data("[]"))
        _ = try await move.link.people()
        XCTAssertEqual(seat.play.transport.requests.last?.url.path, "/v3/play/tide/rooms/\(Sample.roomID)/people")
        XCTAssertEqual(seat.play.transport.requests.last?.headers["Authorization"], "Bearer seat-token")
    }

    func testVoiceOnlyGoesOnWithTheServicesWord() async throws {
        for fields in ["", #","keepVoice":false"#, #","generation":2,"keepVoice":true"#] {
            let seat = try await seat()
            seat.socket.receive(fields.contains("generation") ? #"{"type":"game_changed"\#(fields)}"# : #"{"type":"game_changed","generation":1\#(fields)}"#)
            await eventually { seat.log.ended }
            XCTAssertEqual(seat.log.snapshots.last?.keepsVoice, false)
        }
        // The message got lost, and only the end of the connection arrived.
        let seat = try await seat()
        seat.socket.drop(code: 4012, reason: "")
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "game_changed")
        XCTAssertEqual(seat.log.snapshots.last?.keepsVoice, false)
    }

    func testAConnectionThatMissedItHearsItWhenResuming() async throws {
        let seat = try await seat()
        seat.play.transport.on("resume", .refusal(409, "game_changed"))
        seat.socket.drop()
        await seat.time.fire(.milliseconds(150))
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "game_changed")
        seat.play.transport.on("resume", .data(Sample.ticket("t2")))
        let move = try await seat.room.follow()
        XCTAssertEqual(move.game, "tide")
    }

    func testPassingFailuresOnTheWayAreTriedAgain() async throws {
        let seat = try await seat()
        await change(seat)
        seat.play.transport.on("handoff", .error(.offline), .refusal(503, "worker_unavailable"), .data(Self.handoff))
        // The host has chosen once more meanwhile.
        seat.play.transport.on("resume", .refusal(409, "game_changed"), .data(Sample.ticket("t3")))
        let moving = Task { try await seat.room.follow() }
        for (count, pause) in [300, 600, 1200].enumerated() {
            await eventually { seat.play.transport.requests(to: "handoff").count == count + 1 }
            await seat.time.fire(.milliseconds(pause))
        }
        let move = try await moving.value
        XCTAssertEqual(move.game, "tide")
        XCTAssertEqual(seat.play.transport.requests(to: "handoff").count, 4)
    }

    func testARefusalIsTheEnd() async throws {
        for (status, code) in [(409, "reservation_lost"), (409, "session_moved"), (404, "unavailable"), (401, "unauthorized"), (409, "conflict")] {
            let seat = try await seat()
            await change(seat)
            seat.play.transport.on("handoff", .refusal(status, code))
            await assertCode(code) { try await seat.room.follow() }
            XCTAssertEqual(seat.play.transport.requests(to: "handoff").count, 1)
            XCTAssertEqual(seat.play.transport.requests(to: "resume").count, 0)
        }
    }

    func testAnAnswerThatMakesNoSenseMovesNobody() async throws {
        for answer in [#"{"game":"link_1","version":9,"generation":1,"token":"t"}"#, #"{"game":"tide","version":9,"generation":0,"token":"t"}"#,
                       #"{"game":"../me","version":9,"generation":1,"token":"t"}"#, #"{"game":"tide","version":9,"generation":1,"token":""}"#] {
            let seat = try await seat()
            await change(seat)
            seat.play.transport.on("handoff", .data(answer))
            let moving = Task { try await seat.room.follow() }
            for pause in [300, 600] { await seat.time.fire(.milliseconds(pause)) }
            await eventually { seat.play.transport.requests(to: "handoff").count == 3 }
            moving.cancel()
            _ = await moving.result
            XCTAssertEqual(seat.play.transport.requests(to: "resume").count, 0)
        }
    }

    // MARK: Coming back

    /// The room changed its game while this login was away, and still holds the seat from before.
    private func away(_ handoff: ScriptedTransport.Answer) throws -> Harness {
        let play = try Harness()
        play.transport.on("join", .refusal(409, "already_joined"))
        play.transport.on("handoff", handoff)
        play.dialer.on(ScriptedDialer.welcome(Sample.room(#","generation":1"#)))
        return play
    }

    func testAPlayerComesBackToTheirSeat() async throws {
        let play = try away(.data(#"{"game":"test","version":4,"generation":1,"token":"seat-token"}"#))
        _ = try await play.join()
        XCTAssertEqual(play.transport.paths, ["account"] + ["join", "handoff", "resume"].map { "rooms/\(Sample.roomID)/" + $0 })
        XCTAssertEqual(play.transport.requests.last?.headers["Authorization"], "Bearer seat-token")

        // It went on once more meanwhile, so this is not the game to open.
        let late = try away(.data(Self.handoff))
        await assertCode("game_changed") { try await late.join() }
        await eventually { late.dialer.sockets.last?.commands.first?["type"]?.string == "leave" }

        // Somebody plays there with the same login, on another device.
        let busy = try away(.refusal(409, "reservation_lost"))
        await assertCode("already_joined") { try await busy.join() }
    }
}
