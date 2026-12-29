import XCTest
@testable import OnvoPlay

/// A page that attacks its host while everything around it changes.
final class GameSessionHostileTests: XCTestCase {
    /// In every text that a game must never see.
    private static let secret = "SECRET"

    private static func room(_ number: Int, documents: FakeDocuments) -> FakeRoom {
        var room = RoomSnapshot.fixture(audience: RoomAudience(group: RoomGroup(id: "red", label: "Red"), scope: "s1"))
        room.listing.id = "room-\(number)"
        room.listing.name = secret
        room.policy = RoomPolicy(voiceIncluded: true, tier: secret, expiresAt: nil, audioBitrate: 1, warningSeconds: 1)
        room.requests = [RoomJoinRequest(id: secret, member: secret, expiresAt: 1)]
        room.banned = [secret]
        room.members[0].role = secret
        room.members[1].group = secret
        return FakeRoom(room, documents: documents)
    }

    func testThousandsOfHostileMessages() async throws {
        for seed in 1 ... 2 as ClosedRange<UInt64> { try await attack(seed: seed) }
    }

    private func attack(seed: UInt64) async throws {
        var page = HostilePage(seed: seed)
        let service = FakeService(), documents = FakeDocuments(name: "room")
        let bench = SessionBench(game: PlayGame(id: "moss", title: Self.secret, online: true), service: service)
        var rooms = [Self.room(0, documents: documents)]
        await bench.connect()
        await bench.enter(rooms[0], service: service)
        let start = bench.time.withLock { $0 }

        for step in 0 ..< 200 {
            let sessions = [String](repeating: await bench.session.sessionID, count: 6) + ["", "id-1", "null"]
            for _ in 0 ..< 25 { bench.session.receive(page.message(sessions: sessions), gesture: page.next() % 2 == 0) }
            bench.time.withLock { $0 += Double(page.next() % 200) }
            let room = rooms[rooms.count - 1]
            switch step % 20 {
            case 3: room.change { $0.audience.scope = $0.audience.scope == "s1" ? "s2" : "s1" }
            case 5: room.change { $0.status = .reconnecting }
            case 6: room.change { $0.status = .connected; $0.version += 1 }
            case 8: await bench.session.setPageSuspended(true)
            case 9: room.say(.chat(RoomChatMessage(id: Self.secret, from: "other", text: Self.secret, target: .room)))
            case 10: await bench.session.setPageSuspended(false)
            case 11: room.state.withLock { $0.refusal = PlayError(Self.secret) }
            case 12: documents.failure.withLock { $0 = PlayError(Self.secret) }
            case 13:
                room.state.withLock { $0.refusal = nil }
                documents.failure.withLock { $0 = nil }
            case 15:
                await bench.session.pageLost()
                await bench.session.pageConnected()
                bench.session.receive(#"{"type":"ready"}"#, gesture: false)
            case 18: await bench.session.leaveRoom()
            case 19:
                rooms.append(Self.room(rooms.count, documents: documents))
                let next = rooms[rooms.count - 1]
                service.entrance.withLock { $0 = { _ in next } }
                await bench.session.createRoom(RoomOptions())
            default: break
            }
        }

        // Still working, and a new page starts clean.
        await bench.session.pageConnected()
        bench.session.receive(#"{"type":"ready"}"#, gesture: false)
        bench.time.withLock { $0 += 1000 }
        await bench.settle()
        let elapsed = bench.time.withLock { $0 } - start
        checkMessages(bench.page.values)
        checkCalls(rooms.flatMap(\.calls), elapsed: elapsed)
        let positions = bench.app.values.filter { if case .positions = $0 { true } else { false } }
        XCTAssertLessThanOrEqual(Double(positions.count), elapsed / 80 + 1)
        let documentCalls = documents.calls.values.count + service.account.calls.values.count + service.shared.calls.values.count
        XCTAssertLessThanOrEqual(documentCalls, 12 * (Int(elapsed / 1000) + 1))
        XCTAssertGreaterThan(documentCalls, 0)
        await bench.close()
    }

    private func checkMessages(_ messages: [String]) {
        let codes: Set<String> = [
            "session_changed", "group_changed", "too_large", "offline", "invalid_command", "invalid_event", "stale_version", "rate_limit",
            "rate_limited", "validation_failed", "storage_unavailable", "unavailable", "joining",
        ]
        for message in messages {
            XCTAssertFalse(message.contains(Self.secret), message)
            guard let fields = try? JSONSlices(message), let type = fields.string("type") else { return XCTFail(message) }
            XCTAssertTrue(["view", "ack", "event", "sync", "signal", "data"].contains(type), message)
            if let error = fields.string("error") { XCTAssertTrue(codes.contains(error), error) }
        }
    }

    private func checkCalls(_ calls: [String], elapsed: Double) {
        let moves = calls.filter { $0.hasPrefix("signal ") || $0.hasPrefix("sync ") }, commands = calls.filter { $0.hasPrefix("send ") || $0.hasPrefix("state ") }
        XCTAssertGreaterThan(moves.count, 0)
        XCTAssertGreaterThan(commands.count, 0)
        XCTAssertLessThanOrEqual(Double(moves.count), 4 + elapsed * 0.03)
        XCTAssertLessThanOrEqual(commands.count, 48 * (Int(elapsed / 1000) + 1))
        for call in commands { XCTAssertLessThan(call.utf8.count, GameSession.maxPayloadBytes + 100) }
        // Only what the page may do: no moderation, no chat, no leaving on its own.
        let others = Set(calls).subtracting(moves).subtracting(commands)
        XCTAssertEqual(others, ["leave"])
    }

    /// The longest messages the relay lets through, in the shapes that cost the most.
    func testTheLargestMessagesAreHandledInTime() async {
        let service = FakeService(), bench = SessionBench(service: service)
        await bench.connect()
        await bench.enter(Self.room(0, documents: FakeDocuments(name: "room")), service: service)
        let session = await bench.session.sessionID
        let many = (0 ..< 30_000).map { "\"\($0)\":1" }.joined(separator: ",")
        let same = [String](repeating: #""a":1"#, count: 40_000).joined(separator: ",")
        let digits = String(repeating: "7", count: 250_000)
        let escapes = String(repeating: #"\u00e9"#, count: 40_000)
        let deep = String(repeating: #"{"a":["#, count: 40_000)
        let payloads = ["{\(many)}", "{\(same)}", digits, "0." + digits, "1e" + digits, "\"\(escapes)\"", deep]
        let start = ContinuousClock.now
        for payload in payloads {
            for head in [#""type":"positions","positions""#, #""type":"signal","payload""#, #""type":"ready","graphics""#,
                         #""id":1,"type":"storage","payload""#, #""type":"event","id""#, #""x":1,"type""#] {
                bench.time.withLock { $0 += 1000 }
                bench.session.receive(#"{"session":"\#(session)",\#(head):\#(payload)}"#, gesture: true)
                await bench.settle()
            }
        }
        // Far above what it takes, and far below what anything quadratic would take.
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(30))
        await bench.close()
    }
}
