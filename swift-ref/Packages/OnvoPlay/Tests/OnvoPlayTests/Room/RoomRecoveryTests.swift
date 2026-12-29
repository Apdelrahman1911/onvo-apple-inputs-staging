import XCTest
@testable import OnvoPlay

final class RoomRecoveryTests: XCTestCase {
    private func resumes(_ seat: Seat) -> Int { seat.play.transport.requests(to: "resume").count }

    // MARK: Resuming

    func testALostConnectionIsResumedWithANewTicket() async throws {
        let seat = try await Seat()
        let first = seat.socket
        let open = Task { try await seat.room.perform(.ready(true)) }
        await eventually { first.commands.count == 1 }
        first.drop()
        await assertCode("connection_lost") { try await open.value }
        await assertCode("offline") { try await seat.room.perform(.ready(true)) }
        await seat.time.fire(.milliseconds(150))
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
        XCTAssertEqual(seat.play.dialer.sockets.count, 2)
        XCTAssertEqual(seat.socket.subprotocol, "onvo.v1.0001")
        XCTAssertEqual(seat.socket.sent, [.text(#"{"v":1,"type":"auth","ticket":"t2"}"#)])
        XCTAssertEqual(seat.play.transport.requests(to: "resume")[0].body, "{}")
        // The answer to an old command must not reach a new one, so the numbers go on.
        let (command, _) = try await seat.answered { try await $0.perform(.ready(true)) }
        XCTAssertEqual(command["id"]?.string, "2")
    }

    func testBacksOffLikeTheJavaScriptSDK() async throws {
        let seat = try await Seat()
        seat.time.setDice(0.5)
        seat.play.transport.on("resume", .refusal(503, "worker_unavailable"))
        let start = seat.time.now()
        seat.socket.drop()
        // Seven listed delays, then about three seconds until the window of sixty is over.
        for (index, delay) in [150, 400, 900, 1800, 2500, 3200, 3500].enumerated() {
            await seat.time.fire(.milliseconds(delay + 50))
            await eventually { resumes(seat) == index + 1 }
        }
        while seat.time.now() - start < .seconds(60) {
            let before = resumes(seat)
            await seat.time.fire(.milliseconds(3500))
            await eventually { resumes(seat) == before + 1 }
        }
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "reconnect_failed")
        XCTAssertEqual(resumes(seat), 21)
        XCTAssertEqual(seat.play.dialer.sockets.count, 1)
    }

    func testWithoutARecoveryWindowSevenAttemptsAreMade() async throws {
        let seat = try await Seat(ticket: #"{"roomId":"\#(Sample.roomID)","ticket":"t"}"#)
        seat.play.transport.on("resume", .error(.offline))
        seat.socket.drop()
        for delay in Recovery.delays { await seat.time.fire(.milliseconds(Int(delay))) }
        await eventually { seat.log.ended }
        XCTAssertEqual(resumes(seat), 7)
        XCTAssertNil(seat.play.dialer.sockets[0].subprotocol)
    }

    func testARefusalEndsTheSeatAtOnce() async throws {
        for (status, code) in [(403, "banned"), (404, "not_found"), (401, "unauthorized"), (409, "unavailable")] {
            let seat = try await Seat()
            seat.play.transport.on("resume", .refusal(status, code))
            seat.socket.drop()
            await seat.time.fire(.milliseconds(150))
            await eventually { seat.log.ended }
            XCTAssertEqual(seat.log.snapshots.last?.reason, code)
            XCTAssertEqual(resumes(seat), 1)
        }
    }

    func testPassingFailuresAreTriedAgain() async throws {
        let failures: [ScriptedTransport.Answer] = [
            .refusal(429, "rate_limited"), .refusal(408, "whatever"), .refusal(500, "internal_error"), .status(502, "<html>"),
            .status(200, "<html>"), .error(.timeout), .error(.offline),
        ]
        for failure in failures {
            let seat = try await Seat()
            seat.play.transport.on("resume", failure, .data(Sample.ticket("t3")))
            seat.socket.drop()
            await seat.time.fire(.milliseconds(150))
            await seat.time.fire(.milliseconds(400))
            await eventually { seat.log.statuses == [.reconnecting, .connected] }
        }
    }

    func testAFailedSocketGetsAnotherTicket() async throws {
        let seat = try await Seat()
        seat.play.transport.on("resume", .data(Sample.ticket("t2")), .data(Sample.ticket("t3")), .data(Sample.ticket("t4")))
        seat.play.dialer.on(ScriptedDialer.refuseUpgrade, { $0.open(); $0.drop() }, ScriptedDialer.welcome())
        seat.socket.drop()
        for delay in [150, 400, 900] { await seat.time.fire(.milliseconds(delay)) }
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
        let tickets = seat.play.dialer.sockets.map { $0.sent.count }
        XCTAssertEqual(tickets, [1, 0, 1, 1])
        XCTAssertEqual(seat.socket.sent, [.text(#"{"v":1,"type":"auth","ticket":"t4"}"#)])
    }

    func testTheRoomCanRefuseAResumedSeat() async throws {
        let seat = try await Seat()
        seat.play.dialer.on { $0.open(); $0.drop(code: 4001, reason: "banned") }
        seat.socket.drop()
        await seat.time.fire(.milliseconds(150))
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "banned")
    }

    func testLeavingStopsResuming() async throws {
        let seat = try await Seat()
        seat.play.transport.on("resume", .never)
        seat.socket.drop()
        await seat.time.fire(.milliseconds(150))
        await eventually { resumes(seat) == 1 }
        await seat.room.leave()
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "left")
        await eventually("no timer left") { seat.time.timers.isEmpty }
        XCTAssertEqual(seat.play.dialer.sockets.count, 1)
    }

    func testMovementStartsOverOnANewSocket() async throws {
        let seat = try await Seat(ticket: Sample.ticket("t", #","motion":1"#))
        seat.play.transport.on("resume", .data(Sample.ticket("t2", #","motion":1"#)))
        for x in 1...2 { _ = try await seat.room.sync("pose", RawJSON(x), toGroup: false) }
        let announced = seat.socket.sent[1]
        seat.socket.drop()
        await seat.time.fire(.milliseconds(150))
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
        _ = try await seat.room.sync("pose", RawJSON(1), toGroup: false)
        XCTAssertEqual(seat.socket.sent.last, announced, "The room forgot the old streams")
    }

    func testMovementWaitingAtTheLossDoesNotBlockTheNewSocket() async throws {
        let seat = try await Seat()
        for x in 1...2 { _ = try await seat.room.sync("pose", RawJSON(x), toGroup: false) }
        await eventually("a pose that waits") { seat.time.timers.contains(.milliseconds(34)) }
        seat.socket.drop()
        await seat.time.fire(.milliseconds(150))
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
        for x in 3...4 { _ = try await seat.room.sync("pose", RawJSON(x), toGroup: false) }
        await seat.time.fire(.milliseconds(34))
        await eventually("both new poses") { seat.socket.commands.map { $0["data"]?.int } == [3, 4] }
    }

    // MARK: Waking up

    func testALiveConnectionSurvivesAPathChange() async throws {
        let seat = try await Seat()
        let first = Task { await seat.room.reconnectNow() }
        await eventually { seat.socket.pings == 1 }
        // Several notices in a row need one check.
        await seat.room.reconnectNow()
        XCTAssertEqual(seat.socket.pings, 1)
        seat.socket.pong()
        await first.value
        await settle()
        XCTAssertEqual(seat.log.events, [])
        XCTAssertEqual(seat.play.dialer.sockets.count, 1)
        XCTAssertNil(seat.socket.closed)
    }

    func testADeadConnectionIsResumedAtOnce() async throws {
        let seat = try await Seat()
        let old = seat.socket
        let check = Task { await seat.room.reconnectNow() }
        await seat.time.fire(.seconds(2))
        await check.value
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
        XCTAssertNotNil(old.closed)
        XCTAssertEqual(resumes(seat), 1)
        XCTAssertFalse(seat.time.timers.contains(.milliseconds(150)))
    }

    func testAFailedPingNeedsNoDeadline() async throws {
        let seat = try await Seat()
        let check = Task { await seat.room.reconnectNow() }
        await eventually { seat.socket.pings == 1 }
        seat.socket.pong(false)
        await check.value
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
    }

    func testWakingUpShortensTheWaitButKeepsADistance() async throws {
        let seat = try await Seat()
        seat.play.transport.on("resume", .refusal(503, "worker_unavailable"))
        seat.socket.drop()
        for delay in [150, 400, 900, 1800] { await seat.time.fire(.milliseconds(delay)) }
        await eventually { seat.time.timers.contains(.milliseconds(2500)) }
        // The last attempt was just now, so even many notices only lead to one attempt a second later.
        for _ in 0..<5 { await seat.room.reconnectNow() }
        await eventually { seat.time.timers.contains(.seconds(1)) }
        for _ in 0..<5 { await seat.room.reconnectNow() }
        await settle()
        XCTAssertEqual(resumes(seat), 4)
        await seat.time.fire(.seconds(1))
        await eventually { resumes(seat) == 5 }
        await eventually("the normal backoff goes on") { seat.time.timers.contains(.milliseconds(3200)) }
        // Long enough after the last attempt the next one starts right away.
        seat.time.advance(by: .seconds(2))
        await seat.room.reconnectNow()
        await eventually { resumes(seat) == 6 }
    }

    func testANoticeGrantsNewAttempts() async throws {
        let seat = try await Seat(ticket: #"{"roomId":"\#(Sample.roomID)","ticket":"t"}"#)
        seat.play.transport.on("resume", .error(.offline))
        seat.socket.drop()
        for delay in Recovery.delays.dropLast() { await seat.time.fire(.milliseconds(Int(delay))) }
        await eventually { seat.time.timers.contains(.milliseconds(3500)) }
        // The path came back just before the last attempt. It may need a moment to work.
        seat.time.advance(by: .milliseconds(3400))
        await seat.room.reconnectNow()
        await eventually { resumes(seat) == 7 }
        seat.play.transport.on("resume", .data(Sample.ticket("t2")))
        await seat.time.fire(.seconds(3))
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
    }

    func testSleepingThroughTheWindowDoesNotEndTheSeat() async throws {
        let seat = try await Seat()
        seat.play.transport.on("resume", .error(.offline))
        seat.socket.drop()
        for delay in Recovery.delays { await seat.time.fire(.milliseconds(Int(delay))) }
        await eventually { seat.time.timers.contains(.seconds(3)) }
        seat.time.advance(by: .seconds(600))
        await eventually { resumes(seat) == 8 }
        // The network comes back a little later than the process.
        seat.play.transport.on("resume", .data(Sample.ticket("t2")))
        await seat.time.fire(.seconds(3))
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
    }

    func testAnUnansweredCommandChecksTheConnection() async throws {
        let seat = try await Seat()
        let command = Task { try await seat.room.perform(.ready(true)) }
        await seat.time.fire(.seconds(5))
        await assertCode("ack_timeout") { try await command.value }
        await eventually { seat.socket.pings == 1 }
        await seat.time.fire(.seconds(2))
        await eventually { seat.log.statuses == [.reconnecting, .connected] }
    }

    func testAClosedRoomIgnoresWakingUp() async throws {
        let seat = try await Seat()
        seat.socket.drop(code: 4002, reason: "ended")
        await eventually { seat.log.ended }
        await seat.room.reconnectNow()
        XCTAssertEqual(resumes(seat), 0)
        XCTAssertEqual(seat.socket.pings, 0)
    }

    // MARK: Renewal

    func testRenewsBeforeTheGrantEnds() async throws {
        let seat = try await Seat()
        seat.play.transport.on("renew", .data(#"{"expiresAt":1,"renewAfterMs":2000}"#), .refusal(503, "unavailable"), .data(#"{"renewAfterMs":10}"#),
                               .refusal(404, "membership_lost"))
        await seat.time.fire(.seconds(3000))
        await seat.time.fire(.seconds(2))
        await seat.time.fire(.seconds(10))
        await seat.time.fire(.seconds(1))
        await eventually { seat.log.ended }
        XCTAssertEqual(seat.log.snapshots.last?.reason, "membership_lost")
        XCTAssertEqual(seat.play.transport.requests(to: "renew").count, 4)
    }

    func testRenewalBelongsToOneConnection() async throws {
        let seat = try await Seat()
        await eventually { seat.time.timers == [.seconds(3000)] }
        seat.socket.drop()
        await eventually { seat.time.timers == [.milliseconds(150)] }
        seat.time.advance(by: .milliseconds(150))
        await eventually { seat.time.timers == [.seconds(3000)] }
        XCTAssertEqual(seat.play.transport.requests(to: "renew").count, 0)
    }
}
