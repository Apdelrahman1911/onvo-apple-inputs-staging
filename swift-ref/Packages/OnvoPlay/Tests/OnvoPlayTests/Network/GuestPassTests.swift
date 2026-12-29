import XCTest
@testable import OnvoPlay

/// The cookie by which the service knows a guest.
final class GuestPassTests: XCTestCase {
    private func grant(_ cookie: String?) -> ScriptedTransport.Answer {
        .status(201, #"{"data":{"token":"guest-grant"}}"#, setCookie: cookie)
    }

    /// Written the way the service writes it.
    private func cookie(_ value: String, maxAge: Int = 7_776_000) -> String {
        "onvo_play_guest=\(value); Max-Age=\(maxAge); Path=/v3; HttpOnly; Secure; SameSite=Strict"
    }

    /// One run of the app with one open game.
    private func player(_ box: PassBox, session: String? = nil, now: @escaping @Sendable () -> Date = { Date() },
                        _ answer: ScriptedTransport.Answer? = nil) throws -> Harness {
        let play = try Harness(session: session, identity: TestIdentity(session: session, guestPass: box.pass(now: now)))
        play.transport.on("rooms", .data("[]"))
        if let answer { play.transport.on("guest", answer) }
        return play
    }

    private func cookies(_ play: Harness) -> [String?] {
        play.transport.requests(to: "guest").map { $0.headers["Cookie"] }
    }

    func testEveryGameAndEveryStartShowsTheSameGuest() async throws {
        let box = PassBox()
        let first = try player(box, grant(cookie("a.b%2Bc%3D")))
        _ = try await first.client.rooms()
        XCTAssertEqual(cookies(first), [nil])

        let second = try player(box, grant(cookie("a.b%2Bc%3D")))
        _ = try await second.client.rooms()
        XCTAssertEqual(cookies(second), ["onvo_play_guest=a.b%2Bc%3D"], "Sent back exactly as it came")
    }

    func testOnlyTheGrantIsAskedForWithThePass() async throws {
        let box = PassBox()
        let play = try player(box, grant(cookie("a")))
        // Even an answer of another route can not replace the pass.
        play.transport.on("rooms", .status(200, #"{"data":[]}"#, setCookie: cookie("other")))
        _ = try await play.client.rooms()
        let again = try player(box, grant(nil))
        _ = try await again.client.rooms()
        _ = try await again.join()
        _ = try? await again.client.sharedDocuments?.list()
        XCTAssertEqual(cookies(again), ["onvo_play_guest=a"])
        let others = again.transport.requests.filter { $0.url.lastPathComponent != "guest" }
        XCTAssertGreaterThan(others.count, 2)
        XCTAssertTrue(others.allSatisfy { $0.headers["Cookie"] == nil })
    }

    func testAMemberNeverShowsThePass() async throws {
        let box = PassBox()
        _ = try await player(box, grant(cookie("a"))).client.rooms()
        let member = try player(box, session: "s1")
        member.transport.on("account", .status(201, #"{"data":{"token":"grant"}}"#, setCookie: cookie("other")))
        _ = try await member.client.rooms()
        XCTAssertTrue(member.transport.requests.allSatisfy { $0.headers["Cookie"] == nil })

        // Signed out again, it is the guest from before.
        let guest = try player(box, grant(nil))
        _ = try await guest.client.rooms()
        XCTAssertEqual(cookies(guest), ["onvo_play_guest=a"])
    }

    func testTheServiceCanReplaceThePass() async throws {
        let box = PassBox()
        for (sent, answer) in [(nil, "a"), ("a", "b"), ("b", "b")] {
            let play = try player(box, grant("edge=1; Expires=Thu, 01 Jan 2026 00:00:00 GMT; Path=/, " + cookie(answer) + ", last=2; Max-Age=0"))
            _ = try await play.client.rooms()
            XCTAssertEqual(cookies(play), [sent.map { "onvo_play_guest=" + $0 }])
        }
    }

    func testARefusalCanCarryThePass() async throws {
        let box = PassBox()
        let play = try player(box, .status(403, #"{"error":{"code":"suspended"}}"#, setCookie: cookie("a")))
        await assertCode("suspended") { try await play.client.rooms() }
        let again = try player(box, grant(nil))
        _ = try await again.client.rooms()
        XCTAssertEqual(cookies(again), ["onvo_play_guest=a"])
    }

    func testThePassEndsWhenTheServiceSaysSo() async throws {
        let box = PassBox()
        _ = try await player(box, grant(cookie("a", maxAge: 3600))).client.rooms()
        let inTime = try player(box, now: { Date() + 3000 }, grant(nil))
        _ = try await inTime.client.rooms()
        XCTAssertEqual(cookies(inTime), ["onvo_play_guest=a"])
        let late = try player(box, now: { Date() + 4000 }, grant(nil))
        _ = try await late.client.rooms()
        XCTAssertEqual(cookies(late), [nil])

        _ = try await player(box, grant(cookie("a", maxAge: 0))).client.rooms()
        XCTAssertNil(box.text, "Taken back")
    }

    func testAPassThatCanNotBeSavedLastsUntilTheAppEnds() async throws {
        let pass = GuestPass(load: { nil }, save: { _ in })
        for sent in [nil, "onvo_play_guest=a"] {
            let play = try Harness(session: nil, identity: TestIdentity(session: nil, guestPass: pass))
            play.transport.on("rooms", .data("[]"))
            play.transport.on("guest", grant(cookie("a")))
            _ = try await play.client.rooms()
            XCTAssertEqual(cookies(play), [sent])
        }
    }

    func testDamagedTextDoesNotStopAGuest() async throws {
        let box = PassBox()
        box.put("{")
        let first = try player(box, grant("onvo_play_guest=a; Max-Age=nan"))
        _ = try await first.client.rooms()
        XCTAssertEqual(cookies(first), [nil], "What was saved can not be read")
        let second = try player(box, grant(nil))
        _ = try await second.client.rooms()
        XCTAssertEqual(cookies(second), ["onvo_play_guest=a"], "An age that is no number does not count")
    }

    func testTwoFirstGamesMakeOneGuest() async throws {
        let pass = PassBox().pass()
        let release = OneShot<Void>()
        let games = try (0..<3).map { _ in
            let play = try Harness(session: nil, identity: TestIdentity(session: nil, guestPass: pass))
            play.transport.on("rooms", .data("[]"))
            return play
        }
        games[0].transport.on("guest", .held(release, .error(.offline)))
        for game in games.dropFirst() { game.transport.on("guest", grant(cookie("a"))) }

        let first = Task { try await games[0].client.rooms() }
        await eventually { !games[0].transport.requests.isEmpty }
        let others = games.dropFirst().map { game in Task { try await game.client.rooms() } }
        await settle()
        XCTAssertTrue(games.dropFirst().allSatisfy { $0.transport.requests.isEmpty })

        // The first one got nothing. Exactly one of the others takes its turn.
        release.resolve(())
        await assertThrows(.offline) { try await first.value }
        for other in others { _ = try await other.value }
        let sent = games.dropFirst().flatMap { cookies($0) }
        XCTAssertEqual(sent.filter { $0 == nil }.count, 1)
        XCTAssertEqual(sent.filter { $0 == "onvo_play_guest=a" }.count, 1)
    }
}
