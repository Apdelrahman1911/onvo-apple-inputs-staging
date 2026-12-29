import XCTest
@testable import OnvoPlay

/// Documents a game asks for: whose they are, the limits and the answers.
final class GameSessionStorageTests: XCTestCase {
    private let meta = #""key":"map","revision":"308996c1-67b6-487a-bed3-f2bc676182c1","bytes":1,"updated_at":"now""#
    private let revision = "308996c1-67b6-487a-bed3-f2bc676182c1"

    func testAnswers() async {
        let service = FakeService(), bench = SessionBench(service: service)
        await bench.connect()
        let cases: [(String, String)] = [
            (#"{"op":"list"}"#, #""result":[{\#(meta)}]"#),
            (#"{"op":"get","key":"map"}"#, #""result":{\#(meta),"value":null}"#),
            (#"{"op":"get","key":"none"}"#, #""result":null"#),
            (#"{"op":"set","key":"map","value":{"b":1,"a":2},"revision":null}"#, #""result":{\#(meta)}"#),
            (#"{"op":"delete","key":"map","revision":"\#(revision)"}"#, #""result":{"ok":true}"#),
            (#"{"op":"sharedList"}"#, #""result":[{\#(meta)}]"#),
            (#"{"op":"sharedGet","key":"map"}"#, #""result":{\#(meta),"value":null}"#),
            // A forgotten revision is not the same as creating.
            (#"{"op":"set","key":"map","value":1}"#, #""error":"validation_failed""#),
            (#"{"op":"set","key":"map","revision":null}"#, #""error":"validation_failed""#),
            (#"{"op":"delete","key":"map","revision":null}"#, #""error":"validation_failed""#),
            (#"{"op":"get","key":"../map"}"#, #""error":"validation_failed""#),
            (#"{"op":"clear"}"#, #""error":"invalid_command""#),
            (#"{"op":"list","scope":"room","collection":"coats"}"#, #""error":"offline""#),
            (#"{"op":"sharedList","scope":"room","collection":"coats"}"#, #""error":"invalid_command""#),
        ]
        for (index, (payload, answer)) in cases.enumerated() {
            bench.time.withLock { $0 += 1000 }
            let result = await bench.command(index + 1, "storage", payload)
            XCTAssertEqual(result, #"{"type":"ack","id":\#(index + 1),\#(answer)}"#, payload)
        }
        XCTAssertEqual(service.account.calls.values, [
            "account list", "account get map", "account get none", #"account set map {"b":1,"a":2} new"#, "account delete map",
        ])
        XCTAssertEqual(service.shared.calls.values, ["shared list", "shared get map"])
        XCTAssertEqual(bench.device.calls.values, [])
        await bench.close()
    }

    func testPreviewsAndGuestsStayOnTheDevice() async {
        let preview = PlayGame(id: "link_1", title: "Draft", online: true, isPreview: true)
        let signedIn = FakeService()
        for (bench, hasShared) in [
            (SessionBench(service: FakeService(hasAccount: false)), true), (SessionBench(game: preview, service: signedIn), false),
            (SessionBench(service: nil), false),
        ] {
            await bench.connect()
            XCTAssertTrue(bench.messages[0].hasSuffix(#""storageMode":"device"}"#))
            _ = await bench.command(1, "storage", #"{"op":"list"}"#)
            XCTAssertEqual(bench.device.calls.values, ["device list"])
            let shared = await bench.command(2, "storage", #"{"op":"sharedList"}"#)
            XCTAssertEqual(shared, #"{"type":"ack","id":2,"result":[\#(hasShared ? "{\(meta)}" : "")]}"#)
            await bench.close()
        }
        XCTAssertEqual(signedIn.account.calls.values + signedIn.shared.calls.values, [])
    }

    func testOnlySafeErrorsReachTheGame() async {
        let service = FakeService(), bench = SessionBench(service: service)
        await bench.connect()
        struct Odd: Error {}
        let cases: [(any Error, String)] = [
            (PlayError("conflict", status: 409), "conflict"), (PlayError("quota_exceeded"), "quota_exceeded"),
            (PlayError("internal_error", status: 500), "storage_unavailable"), (PlayError.timeout, "storage_unavailable"),
            (Odd(), "storage_unavailable"), (CancellationError(), "storage_unavailable"),
        ]
        for (index, (error, code)) in cases.enumerated() {
            service.account.failure.withLock { $0 = error }
            let answer = await bench.command(index + 1, "storage", #"{"op":"list"}"#)
            XCTAssertEqual(answer, #"{"type":"ack","id":\#(index + 1),"error":"\#(code)"}"#)
        }
        await bench.close()
    }

    func testFourAtATimeAndTwelveASecond() async {
        let service = FakeService(), bench = SessionBench(service: service)
        await bench.connect()
        bench.time.withLock { $0 += 1000 }
        service.account.hold()
        for id in 1 ... 5 { await bench.post(id, "storage", #"{"op":"list"}"#) }
        let fifth = await bench.answer(5)
        XCTAssertEqual(fifth, #"{"type":"ack","id":5,"error":"rate_limited"}"#)
        service.account.release()
        for id in 1 ... 4 { _ = await bench.answer(id) }
        for id in 6 ... 12 {
            let answer = await bench.command(id, "storage", #"{"op":"list"}"#)
            XCTAssertEqual(answer?.contains("result"), true)
        }
        let over = await bench.command(13, "storage", #"{"op":"list"}"#)
        XCTAssertEqual(over, #"{"type":"ack","id":13,"error":"rate_limited"}"#)
        bench.time.withLock { $0 += 1000 }
        let later = await bench.command(14, "storage", #"{"op":"list"}"#)
        XCTAssertEqual(later?.contains("result"), true)
        await bench.close()
    }

    func testAnAnswerOnlyReachesTheRoomThatAsked() async {
        let service = FakeService(), bench = SessionBench(service: service)
        let room = FakeRoom(.fixture(audience: RoomAudience(scope: "s1")))
        await bench.connect()
        await bench.enter(room, service: service)
        let plans = #"{"op":"list","scope":"room","collection":"plans","groupScope":"s1"}"#
        let allowed = await bench.command(1, "storage", plans)
        XCTAssertEqual(allowed?.contains("result"), true)

        let documents = room.state.withLock { $0.documents }
        documents.hold()
        await bench.post(2, "storage", plans)
        await bench.wait("second call") { documents.calls.values.count == 2 }
        room.change { $0.audience.scope = "s2" }
        await bench.wait("new group") { await bench.session.currentRoom()?.audience.scope == "s2" }
        documents.release()
        let moved = await bench.answer(2)
        XCTAssertEqual(moved, #"{"type":"ack","id":2,"error":"group_changed"}"#)
        let old = await bench.command(3, "storage", plans)
        XCTAssertEqual(old, #"{"type":"ack","id":3,"error":"group_changed"}"#)
        // Other collections do not belong to a group.
        let coats = await bench.command(4, "storage", #"{"op":"list","scope":"room","collection":"coats","groupScope":"s1"}"#)
        XCTAssertEqual(coats?.contains("result"), true)

        room.change { $0.status = .reconnecting }
        await bench.wait("reconnecting") { await bench.session.currentRoom()?.status == .reconnecting }
        let offline = await bench.command(5, "storage", #"{"op":"list","scope":"room","collection":"coats"}"#)
        XCTAssertEqual(offline, #"{"type":"ack","id":5,"error":"offline"}"#)

        service.account.hold()
        await bench.post(6, "storage", #"{"op":"list"}"#)
        await bench.wait("own call") { !service.account.calls.values.isEmpty }
        await bench.session.leaveRoom()
        service.account.release()
        let left = await bench.answer(6)
        XCTAssertEqual(left, #"{"type":"ack","id":6,"error":"session_changed"}"#)
        await bench.close()
    }
}
