import XCTest
@testable import OnvoPlay

final class RoomAdmissionTests: XCTestCase {
    private final class Progress: Sendable {
        private let state = Locked<[RoomWait]>([])
        var steps: [RoomWait] { state.withLock { $0 } }
        func add(_ step: RoomWait) { state.withLock { $0.append(step) } }
    }

    private func auth(_ socket: ScriptedSocket) -> [String] {
        socket.sent.compactMap { if case .text(let text) = $0, text.contains(#""type":"auth""#) { text } else { nil } }
    }

    // MARK: Waiting for a ticket

    func testWaitsInLineToCreateARoom() async throws {
        let play = try Harness()
        play.time.setDice(0.5)
        play.transport.on("rooms", .refusal(429, "room_queued", #"{"position":3,"retryAfterMs":2000}"#),
                          .refusal(429, "room_queued", #"{"position":1,"retryAfterMs":10}"#), .refusal(429, "room_queued", #"{"position":1,"retryAfterMs":99000}"#),
                          .data(Sample.ticket(), 201))
        let progress = Progress()
        let entry = Task { try await play.client.create(RoomOptions(name: "Mine", capacity: 4)) { progress.add($0) } }
        // At least one second and at most fifteen, plus up to a quarter so that clients spread out.
        for pause in [2125, 1125, 15_125] { await play.time.fire(.milliseconds(pause)) }
        let room = try await entry.value
        XCTAssertEqual(room.id, Sample.roomID)
        XCTAssertEqual(progress.steps, [.queue(position: 3), .queue(position: 1), .queue(position: 1)])
        let requests = play.transport.requests(to: "rooms")
        XCTAssertEqual(requests.count, 4)
        XCTAssertEqual(try JSONValue(parsing: requests[0].body!)["name"]?.string, "Mine")
        XCTAssertEqual(play.transport.requests(to: "cancel").count, 0)
    }

    func testGivingUpFreesThePlaceInLine() async throws {
        let play = try Harness()
        play.transport.on("rooms", .refusal(429, "room_queued", #"{"position":3,"retryAfterMs":2000}"#))
        play.transport.on("cancel", .data(#"{"ok":true}"#))
        let entry = Task { try await play.client.create(RoomOptions()) { _ in } }
        await eventually { play.time.timers.contains(.seconds(2)) }
        entry.cancel()
        await assertThrows(.cancelled) { try await entry.value }
        await eventually { play.transport.paths.last == "queue/cancel" }
        XCTAssertEqual(play.transport.requests.last?.headers["Authorization"], "Bearer grant")
    }

    func testWaitsForCapacityOnlyToJoin() async throws {
        let play = try Harness()
        play.transport.on("join", .refusal(429, "connection_capacity", #"{"retryAfterMs":1000}"#), .data(Sample.ticket()))
        let progress = Progress()
        let entry = Task { try await play.client.join(Sample.roomID, RoomJoinOptions(code: "abcd")) { progress.add($0) } }
        await play.time.fire(.seconds(1))
        _ = try await entry.value
        XCTAssertEqual(progress.steps, [.capacity])
        XCTAssertEqual(play.transport.requests(to: "join").map(\.body), Array(repeating: #"{"code":"abcd"}"#, count: 2))

        play.transport.on("rooms", .refusal(429, "connection_capacity", #"{"retryAfterMs":1000}"#))
        await assertThrows(PlayError("connection_capacity", status: 429, retryAfter: .seconds(1))) { try await play.client.create(RoomOptions()) { _ in } }
        play.transport.on("join", .refusal(409, "full"))
        await assertThrows(PlayError("full", status: 409)) { try await play.join() }
    }

    func testCancellingACapacityWaitIsQuiet() async throws {
        let play = try Harness()
        play.transport.on("join", .refusal(429, "connection_capacity", #"{"retryAfterMs":1000}"#))
        let entry = Task { try await play.join() }
        await eventually { !play.time.timers.isEmpty }
        entry.cancel()
        await assertThrows(.cancelled) { try await entry.value }
        await settle()
        XCTAssertEqual(play.transport.paths.last, "rooms/\(Sample.roomID)/join")
    }

    // MARK: The ticket

    func testAuthenticatesWithTheTicketInTheFirstFrame() async throws {
        let play = try Harness()
        play.transport.on("join", .data(Sample.ticket("secret", #","motion":1,"socketUrl":"wss://edge.invalid/v3/play/socket""#)))
        let room = try await play.join()
        let socket = play.dialer.sockets[0]
        XCTAssertEqual(socket.url.absoluteString, "wss://edge.invalid/v3/play/socket")
        XCTAssertEqual(socket.subprotocol, "onvo.v1.0001")
        XCTAssertEqual(socket.sent, [.text(#"{"v":1,"type":"auth","ticket":"secret","motion":1}"#)])
        let snapshot = await room.snapshot()
        XCTAssertEqual(snapshot.status, .connected)
        XCTAssertEqual(snapshot.selfID, Sample.me)
        XCTAssertEqual(snapshot.state.text, #"{"b":1.0,"a":[]}"#)
    }

    func testAnUnsafeSocketAddressNeverGetsTheTicket() async throws {
        let play = try Harness()
        play.transport.on("join", .data(Sample.ticket("secret", #","socketUrl":"ws://edge.invalid/v3/play/socket""#)))
        await assertCode("invalid_endpoint") { try await play.join() }
        XCTAssertEqual(play.dialer.sockets.count, 0)
    }

    func testAFailedUpgradeKeepsTheTicket() async throws {
        let play = try Harness()
        play.dialer.on(ScriptedDialer.refuseUpgrade, ScriptedDialer.refuseUpgrade, ScriptedDialer.welcome())
        play.time.setDice(0.5)
        let entry = Task { try await play.join() }
        await play.time.fire(.milliseconds(225))
        await play.time.fire(.milliseconds(375))
        _ = try await entry.value
        XCTAssertEqual(play.dialer.sockets.map { auth($0).count }, [0, 0, 1])
        XCTAssertEqual(play.transport.requests(to: "join").count, 1)
    }

    func testThreeFailedUpgradesAreEnough() async throws {
        let play = try Harness()
        play.dialer.on(ScriptedDialer.refuseUpgrade)
        let entry = Task { try await play.join() }
        await play.time.fire(.milliseconds(150))
        await play.time.fire(.milliseconds(300))
        await assertCode("connection_lost") { try await entry.value }
        XCTAssertEqual(play.dialer.sockets.count, 3)
    }

    func testUpgradesShareFiveSeconds() async throws {
        let play = try Harness()
        play.dialer.on({ [time = play.time] socket in
            time.advance(by: .milliseconds(4900))
            socket.drop()
        })
        await assertThrows(.timeout) { try await play.join() }
        XCTAssertEqual(play.dialer.sockets.count, 1)
    }

    func testALossAfterTheTicketWasSentNeverSendsItAgain() async throws {
        let play = try Harness()
        play.dialer.on { socket in
            socket.open()
            socket.drop()
        }
        await assertCode("connection_lost") { try await play.join() }
        XCTAssertEqual(play.dialer.sockets.count, 1)
        XCTAssertEqual(play.transport.requests(to: "join").count, 1)
    }

    func testTheRoomCanRefuseTheTicket() async throws {
        let cases: [(ScriptedDialer.Behavior, String)] = [
            ({ $0.open(); $0.drop(code: 4000, reason: "invalid_ticket") }, "invalid_ticket"),
            ({ $0.open(); $0.drop(code: 4003) }, "denied"),
            ({ $0.open(); $0.receive("not json") }, "bad_frame"),
            ({ $0.open(); $0.receive([1, 2]) }, "bad_frame"),
            ({ $0.open(); $0.receive(#"{"type":"room"}"#) }, "unexpected_welcome"),
            ({ $0.open(); $0.receive(Sample.welcome(Sample.room(id: "other"))) }, "unexpected_welcome"),
        ]
        for (behavior, code) in cases {
            let play = try Harness()
            play.dialer.on(behavior)
            await assertCode(code) { try await play.join() }
            XCTAssertEqual(play.dialer.sockets.count, 1)
        }
    }

    func testASilentServerTimesOut() async throws {
        let play = try Harness()
        play.dialer.on { $0.open() }
        let entry = Task { try await play.join() }
        await play.time.fire(.seconds(5))
        await assertThrows(.timeout) { try await entry.value }
        XCTAssertNotNil(play.dialer.sockets[0].closed)
    }

    // MARK: Approval

    private func waiting(_ fields: String) -> String { #"{"type":"waiting","roomId":"\#(Sample.roomID)","expiresAt":1798149453637\#(fields)}"# }

    func testWaitsForTheHost() async throws {
        let play = try Harness()
        let frame = waiting(#","waitMs":60000"#)
        play.dialer.on { $0.open(); $0.receive(frame) }
        let progress = Progress()
        let entry = Task { try await play.client.join(Sample.roomID, RoomJoinOptions()) { progress.add($0) } }
        await eventually { !progress.steps.isEmpty && play.time.timers == [.seconds(65)] }
        XCTAssertEqual(progress.steps, [.approval(expiresAt: Date(timeIntervalSince1970: 1_798_149_453.637))])
        play.time.advance(by: .seconds(50))
        play.dialer.sockets[0].receive(Sample.welcome())
        let room = try await entry.value
        XCTAssertEqual(room.id, Sample.roomID)
        await eventually { !play.time.timers.contains(.seconds(15)) }
    }

    func testAnUnansweredRequestExpires() async throws {
        for (fields, limit) in [(#","waitMs":1000"#, 6), ("", 65), (#","waitMs":-5"#, 5), (#","waitMs":1.5"#, 65), (#","waitMs":999999999"#, 86_405)] {
            let play = try Harness()
            let frame = waiting(fields)
            play.dialer.on { $0.open(); $0.receive(frame) }
            let progress = Progress()
            let entry = Task { try await play.client.join(Sample.roomID, RoomJoinOptions()) { progress.add($0) } }
            await eventually { !progress.steps.isEmpty }
            await play.time.fire(.seconds(limit))
            await assertCode("request_expired") { try await entry.value }
        }
    }

    func testTheHostDeclines() async throws {
        let play = try Harness()
        let frame = waiting("")
        play.dialer.on { $0.open(); $0.receive(frame); $0.drop(code: 4002, reason: "declined") }
        await assertCode("declined") { try await play.join() }
    }

    func testGivingUpWhileWaitingClosesTheSocket() async throws {
        let play = try Harness()
        let frame = waiting("")
        play.dialer.on { $0.open(); $0.receive(frame) }
        let entry = Task { try await play.join() }
        await eventually { play.time.timers == [.seconds(65)] }
        entry.cancel()
        await assertThrows(.cancelled) { try await entry.value }
        XCTAssertNotNil(play.dialer.sockets[0].closed)
    }
}
