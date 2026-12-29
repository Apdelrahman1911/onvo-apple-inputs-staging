import XCTest
@testable import OnvoPlay

final class PlayClientTests: XCTestCase {
    // MARK: Grants

    func testAMemberExchangesTheAccountTokenOnce() async throws {
        let play = try Harness()
        play.transport.on("rooms", .data("[]"))
        async let first = play.client.rooms()
        async let second = play.client.rooms()
        _ = try await (first, second)
        _ = try await play.client.rooms()
        let exchange = play.transport.requests(to: "account")
        XCTAssertEqual(exchange.count, 1)
        XCTAssertEqual(exchange[0].headers["Authorization"], "Bearer account-1")
        XCTAssertEqual(exchange[0].body, #"{"version":4}"#)
        XCTAssertEqual(play.transport.requests(to: "rooms").map { $0.headers["Authorization"] }, Array(repeating: "Bearer grant", count: 3))
    }

    func testAGuestNeverSendsAToken() async throws {
        let play = try Harness(session: nil, version: nil)
        play.transport.on("rooms", .data("[]"))
        _ = try await play.client.rooms()
        XCTAssertEqual(play.transport.paths, ["guest", "rooms"])
        XCTAssertNil(play.transport.requests[0].headers["Authorization"])
        XCTAssertEqual(play.transport.requests[0].body, "{}")
        XCTAssertFalse(play.client.hasAccount)
        XCTAssertNil(play.client.accountDocuments)
        await assertCode("account_required") { try await play.client.me() }
    }

    func testARefusedTokenIsRefreshedOnce() async throws {
        let play = try Harness()
        play.transport.on("rooms", .data("[]"))
        play.transport.on("account", .refusal(401, "unauthorized"), .data(#"{"token":"grant"}"#, 201))
        _ = try await play.client.rooms()
        XCTAssertEqual(play.transport.requests(to: "account").map { $0.headers["Authorization"] }, ["Bearer account-1", "Bearer account-2"])

        let refused = try Harness()
        refused.transport.on("account", .refusal(401, "unauthorized"))
        await assertThrows(PlayError("unauthorized", status: 401)) { try await refused.client.rooms() }
        XCTAssertEqual(refused.transport.paths, ["account", "account"])
        XCTAssertEqual(refused.identity.refreshes, 1)
    }

    func testAMissingTokenIsRestoredFirst() async throws {
        let play = try Harness(identity: TestIdentity(token: nil))
        play.transport.on("rooms", .data("[]"))
        _ = try await play.client.rooms()
        XCTAssertEqual(play.transport.requests[0].headers["Authorization"], "Bearer account-2")

        let empty = try Harness(identity: TestIdentity(token: nil, refreshed: nil))
        await assertCode("account_required") { try await empty.client.rooms() }
        XCTAssertEqual(empty.transport.requests, [])
    }

    func testAStaleGrantIsReplacedOnce() async throws {
        for code in ["invalid_grant", "unauthorized"] {
            let play = try Harness()
            play.transport.on("rooms", .refusal(401, code), .data("[]"))
            _ = try await play.client.rooms()
            XCTAssertEqual(play.transport.paths, ["account", "rooms", "account", "rooms"])

            play.transport.on("rooms", .refusal(401, code))
            await assertCode(code) { try await play.client.rooms() }
            XCTAssertEqual(play.transport.requests(to: "rooms").count, 4)
        }
    }

    func testALateRefusalKeepsTheNewerGrant() async throws {
        let play = try Harness()
        let release = OneShot<Void>()
        play.transport.on("benefits", .held(release, .refusal(401, "invalid_grant")), .refusal(403, "over"))
        play.transport.on("rooms", .refusal(401, "invalid_grant"), .data("[]"))
        let slow = Task { try await play.client.benefits() }
        await eventually { !play.transport.requests(to: "benefits").isEmpty }
        _ = try await play.client.rooms()
        XCTAssertEqual(play.transport.requests(to: "account").count, 2)
        release.resolve(())
        await assertCode("over") { try await slow.value }
        XCTAssertEqual(play.transport.requests(to: "account").count, 2)
    }

    func testOtherRefusalsAreNotRepeated() async throws {
        let play = try Harness()
        play.transport.on("rooms", .refusal(403, "suspended"))
        await assertThrows(PlayError("suspended", status: 403)) { try await play.client.rooms() }
        XCTAssertEqual(play.transport.paths, ["account", "rooms"])
    }

    func testALimitOnTheGrantBlocksEveryCaller() async throws {
        for session in ["s1", nil] {
            let play = try Harness(session: session)
            let kind = session == nil ? "guest" : "account"
            play.transport.on(kind, .refusal(429, "rate_limited", #"{"retryAfterMs":12000}"#), .data(#"{"token":"grant"}"#))
            play.transport.on("rooms", .data("[]"))
            let limited = PlayError("rate_limited", status: 429, retryAfter: .seconds(12))
            async let first: Void = assertThrows(limited) { try await play.client.rooms() }
            async let second: Void = assertThrows(limited) { try await play.client.benefits() }
            _ = await (first, second)
            play.time.advance(by: .seconds(3))
            await assertThrows(PlayError("rate_limited", status: 429, retryAfter: .seconds(9))) { try await play.client.info(room: "room") }
            XCTAssertEqual(play.transport.paths, [kind])
            play.time.advance(by: .seconds(9))
            _ = try await play.client.rooms()
            XCTAssertEqual(play.transport.paths, [kind, kind, "rooms"])
        }
    }

    func testANicknameGoesWithTheSeat() async throws {
        let play = try Harness(session: nil)
        let member = Sample.room(me: #","guestName":"Mira""#).replacingOccurrences(of: #""guest":false"#, with: #""guest":true"#)
        play.dialer.on(ScriptedDialer.welcome(member))
        let room = try await play.client.join(Sample.roomID, RoomJoinOptions(guestName: "Mira")) { _ in }
        XCTAssertEqual(play.transport.requests(to: "join").map(\.body), [#"{"guestName":"Mira"}"#])
        let me = await room.snapshot().me
        XCTAssertEqual(me?.nickname, "Mira")
    }

    /// The room matters more than the name when the server is too old to know names.
    func testAnOlderServerGetsTheRequestWithoutTheNickname() async throws {
        let play = try Harness()
        play.transport.on("join", .refusal(422, "validation_failed"), .data(Sample.ticket()))
        play.transport.on("rooms", .refusal(422, "validation_failed"), .data(Sample.ticket(), 201))
        _ = try await play.client.join(Sample.roomID, RoomJoinOptions(anonymous: true, guestName: "Mira")) { _ in }
        _ = try await play.client.create(RoomOptions(anonymous: true, guestName: "Mira")) { _ in }
        for path in ["join", "rooms"] {
            let bodies = play.transport.requests(to: path).compactMap(\.body)
            XCTAssertEqual(bodies.map { $0.contains("Mira") }, [true, false], path)
            XCTAssertTrue(bodies.allSatisfy { $0.contains(#""anonymous":true"#) }, path)
        }

        // Without a name, or with one that is not allowed, there is nothing to try again.
        for (options, code) in [(RoomJoinOptions(code: "x"), "validation_failed"), (RoomJoinOptions(guestName: "@"), "invalid_guest_name")] {
            let play = try Harness()
            play.transport.on("join", .refusal(422, code))
            await assertCode(code) { _ = try await play.client.join(Sample.roomID, options) { _ in } }
            XCTAssertEqual(play.transport.requests(to: "join").count, 1)
        }
    }

    func testAnotherSignInEndsThePlayer() async throws {
        let play = try Harness()
        play.transport.on("rooms", .data("[]"))
        play.identity.signIn(as: "s2")
        await assertThrows(.sessionChanged) { try await play.client.rooms() }
        XCTAssertEqual(play.transport.requests, [])

        let guest = try Harness(session: nil)
        guest.identity.signIn(as: "s1")
        await assertThrows(.sessionChanged) { try await guest.client.rooms() }
    }

    func testASeatDoesNotOutliveTheSignIn() async throws {
        let play = try Harness()
        play.dialer.on { [identity = play.identity] socket in
            identity.signIn(as: "s2")
            ScriptedDialer.welcome()(socket)
        }
        await assertThrows(.sessionChanged) { try await play.join() }
        await eventually { play.dialer.sockets[0].commands.first?["type"]?.string == "leave" }
    }

    func testAnImpatientCallerDoesNotStopTheSharedExchange() async throws {
        let play = try Harness()
        play.transport.on("account", .never)
        let impatient = Task { try await play.client.rooms() }
        await eventually { play.transport.paths == ["account"] }
        impatient.cancel()
        await assertThrows(.cancelled) { try await impatient.value }
    }

    func testAFailedExchangeNobodyWaitedForIsForgotten() async throws {
        let play = try Harness()
        let release = OneShot<Void>()
        play.transport.on("account", .held(release, .error(.offline)), .data(#"{"token":"grant"}"#, 201))
        play.transport.on("rooms", .data("[]"))
        let impatient = Task { try await play.client.rooms() }
        await eventually { play.transport.paths == ["account"] }
        impatient.cancel()
        await assertThrows(.cancelled) { try await impatient.value }
        release.resolve(())
        await settle()
        _ = try await play.client.rooms()
        XCTAssertEqual(play.transport.paths, ["account", "account", "rooms"])
    }

    // MARK: Answers

    func testReadsAnswers() async throws {
        let play = try Harness()
        play.transport.on("me", .data(#"{"id":"1","username":"you","display_name":null,"avatar_url":null,"is_verified":true}"#))
        play.transport.on("people", .data(#"[{"seat":"a","profile":{"id":"2","username":"maya","is_verified":false,"badges":["x"]}}]"#))
        play.transport.on("benefits", .data(#"{"tier":"free","hostedRooms":2,"playSessions":4,"lifetimeSeconds":null,"prioritySeconds":0,"audioBitrate":0,"rates":{"playerHz":15,"roomHz":120,"playerEvents":20,"roomEvents":160},"voiceIncluded":false}"#))
        play.transport.on("info", .data(#"{"id":"r","name":"Night","capacity":8,"creatorCountry":null,"allowedCountries":["DE"],"occupied":3,"playing":2,"listed":true,"requiresApproval":true,"requiresCode":false,"locked":false,"claimOwner":true}"#))
        let me = try await play.client.me()
        XCTAssertEqual(me, RoomPerson(id: "1", username: "you", isVerified: true))
        let people = try await play.join().people()
        XCTAssertEqual(people.first?.profile.badges, ["x"])
        let benefits = try await play.client.benefits()
        XCTAssertNil(benefits.lifetimeSeconds)
        let info = try await play.client.info(room: "r")
        XCTAssertEqual([info.claimOwner, info.requiresApproval], [true, true])
        XCTAssertEqual(play.transport.requests.last?.method, "POST")
        XCTAssertEqual(play.transport.requests.last?.body, "{}")
    }

    func testChecksRoomIDsBeforeAnyRequest() async throws {
        let play = try Harness()
        for room in ["", "a/b", "é", String(repeating: "a", count: 65)] {
            await assertCode("invalid_room") { try await play.client.info(room: room) }
            await assertCode("invalid_room") { try await play.client.join(room, RoomJoinOptions()) { _ in } }
        }
        XCTAssertEqual(play.transport.requests, [])
    }

    func testAPageFromAnIntermediaryIsAnUnavailableService() async throws {
        let cases: [(ScriptedTransport.Answer, PlayError)] = [
            (.status(200, "<html>Sign in to Wi-Fi</html>"), PlayError("service_unavailable")),
            (.status(502, "<html>Bad gateway</html>"), PlayError("service_unavailable", status: 502)),
            (.status(302, ""), PlayError("service_unavailable")),
            (.status(200, "{}"), PlayError("service_unavailable")),
            (.status(200, #"{"data":{"unexpected":1}}"#), PlayError("service_unavailable")),
            (.status(500, "{}"), PlayError("request_failed", status: 500)),
            (.error(.offline), .offline),
        ]
        for (answer, expected) in cases {
            let play = try Harness()
            play.transport.on("rooms", answer)
            await assertThrows(expected) { try await play.client.create(RoomOptions()) { _ in } }
            XCTAssertEqual(play.transport.requests(to: "rooms").count, 1, "The outcome is unknown, so nothing is created twice")
        }
    }

    // MARK: Documents

    private let revision = "308996c1-67b6-487a-bed3-f2bc676182c1"

    func testAccountDocuments() async throws {
        let play = try Harness()
        let documents = try XCTUnwrap(play.client.accountDocuments)
        let meta = #""key":"slot","revision":"\#(revision)","bytes":9,"updated_at":"2026-12-24T21:56:35.513Z""#
        play.transport.on("storage", .data("{\"items\":[{\(meta)}]}"))
        play.transport.on("slot", .data("{\"document\":{\(meta),\"value\":{\"b\":1.0,\"a\":null}}}"), .data("{\"document\":null}"),
                          .data("{\(meta)}"), .data("{\"ok\":true}"), .refusal(409, "conflict"))
        let list = try await documents.list()
        XCTAssertEqual(list.map(\.revision), [revision])
        let stored = try await documents.get("slot")
        XCTAssertEqual(stored?.value.text, #"{"b":1.0,"a":null}"#)
        let missing = try await documents.get("slot")
        XCTAssertNil(missing)
        _ = try await documents.set("slot", RawJSON(trusted: "[1]"), revision: nil)
        try await documents.delete("slot", revision: revision)
        await assertThrows(PlayError("conflict", status: 409)) { try await documents.set("slot", .null, revision: revision) }
        let writes = play.transport.requests(to: "slot").suffix(3)
        XCTAssertEqual(writes.map(\.method), ["PUT", "DELETE", "PUT"])
        XCTAssertEqual(writes.map(\.body), [#"{"value":[1],"revision":null}"#, #"{"revision":"\#(revision)"}"#, #"{"value":null,"revision":"\#(revision)"}"#])
    }

    func testAStoredNullIsADocument() async throws {
        let play = try Harness()
        play.transport.on("slot", .data(#"{"document":{"key":"slot","revision":"r","bytes":4,"updated_at":"","value":null}}"#))
        let stored = try await play.client.accountDocuments?.get("slot")
        XCTAssertEqual(stored?.value, .null)
    }

    func testDocumentsAreCheckedBeforeAnyRequest() async throws {
        let play = try Harness()
        let documents = play.client.accountDocuments!
        await assertThrows(.validationFailed) { try await documents.get("../me") }
        await assertThrows(.validationFailed) { try await documents.set("slot", .null, revision: "old") }
        await assertThrows(.validationFailed) { try await documents.set("slot", RawJSON(String(repeating: "a", count: DocumentRules.maxDocumentBytes)), revision: nil) }
        await assertThrows(.validationFailed) { try await documents.delete("slot", revision: "") }
        XCTAssertEqual(play.transport.requests, [])
    }

    func testSharedDocumentsNeedNoGrantAndAreReadOnly() async throws {
        let play = try Harness(session: nil)
        play.transport.on("shared", .data(#"{"items":[]}"#))
        let documents = try XCTUnwrap(play.client.sharedDocuments)
        _ = try await documents.list()
        XCTAssertEqual(play.transport.requests.map(\.url.path), ["/v3/games/test/shared"])
        XCTAssertNil(play.transport.requests[0].headers["Authorization"])
        await assertCode("forbidden") { try await documents.set("a", .null, revision: nil) }
    }

    func testAPreviewStaysAwayFromPublishedData() throws {
        let play = try Harness(preview: true)
        XCTAssertNil(play.client.accountDocuments)
        XCTAssertNil(play.client.sharedDocuments)
    }
}
