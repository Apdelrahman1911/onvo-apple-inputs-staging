import XCTest
@testable import OnvoPlay

/// What the game sees and sends keeps its order, although the work runs in many tasks.
/// Each test repeats the race, because a single try would mostly pass by luck.
final class GameSessionOrderTests: XCTestCase {
    private func joined(_ snapshot: RoomSnapshot = .fixture()) async -> (SessionBench, FakeRoom) {
        let service = FakeService(), bench = SessionBench(service: service), room = FakeRoom(snapshot)
        await bench.connect()
        await bench.enter(room, service: service)
        await bench.settle()
        return (bench, room)
    }

    func testASavedWorldIsSeenBeforeTheAnswer() async {
        let (bench, room) = await joined()
        // The service sends the new world first and the acknowledgement right after it.
        room.state.withLock {
            $0.onSetState = { room in
                for index in 0 ..< 20 { room.say(.signal(from: "other", name: "play", data: RawJSON(index))) }
                room.change { $0.version += 1 }
            }
        }
        for id in 1 ... 60 {
            // A game that saves again as soon as the last save is done, with the version it was told.
            let answer = await bench.command(id, "save", "\(id)", extra: #","version":\#(id - 1)"#)
            XCTAssertEqual(answer, #"{"type":"ack","id":\#(id)}"#)
            let place = bench.messages.firstIndex { $0 == answer } ?? 0
            XCTAssertTrue(bench.messages[..<place].contains { $0.contains(#""version":\#(id),"online""#) }, "save \(id)")
            bench.time.withLock { $0 += 100 }
        }
        await bench.close()
    }

    func testASaveIsAnsweredWhenTheRoomEndsMeanwhile() async {
        let (bench, room) = await joined()
        // The version of this save never arrives as a change of its own.
        room.state.withLock { $0.onSetState = { room in room.state.withLock { $0.room.version = 9 } } }
        await bench.post(1, "save", "1", extra: #","version":0"#)
        await bench.wait("saved") { room.calls.count == 1 }
        room.change { $0.status = .closed; $0.version = 0 }
        let answer = await bench.answer(1)
        XCTAssertEqual(answer, #"{"type":"ack","id":1}"#)
        await bench.close()
    }

    func testMovementKeepsItsOrder() async {
        let (bench, room) = await joined()
        let session = await bench.session.sessionID
        for round in 0 ..< 200 {
            bench.time.withLock { $0 += 1000 }
            for index in 0 ..< 4 {
                bench.session.receive(#"{"type":"signal","session":"\#(session)","payload":\#(round * 4 + index)}"#, gesture: false)
            }
            await bench.wait("round \(round)") { room.calls.count == round * 4 + 4 }
        }
        XCTAssertEqual(room.calls, (0 ..< 800).map { "signal play \($0)" })
        await bench.close()
    }

    func testDocumentsOnTheDeviceChangeInTheOrderOfTheCalls() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        for round in 0 ..< 40 {
            let device = DeviceDocuments(directory: directory, bucket: "\(round)")
            let bench = SessionBench(service: nil, device: device)
            await bench.connect()
            for id in 1 ... 4 { await bench.post(id, "storage", #"{"op":"set","key":"k","value":\#(id),"revision":null}"#) }
            for id in 1 ... 4 { _ = await bench.answer(id) }
            let stored = try await device.get("k")
            XCTAssertEqual(stored?.value.text, "1", "the first call creates the document and the others conflict")
            await bench.close()
        }
    }
}
