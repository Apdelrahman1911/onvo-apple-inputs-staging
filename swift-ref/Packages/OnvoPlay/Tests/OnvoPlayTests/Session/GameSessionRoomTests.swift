import XCTest
@testable import OnvoPlay

/// Entering, following and leaving a room, and what the game may do in it.
final class GameSessionRoomTests: XCTestCase {
    private let json = { (text: String) in RawJSON(trusted: text) }

    private func joined(_ snapshot: RoomSnapshot = .fixture()) async -> (SessionBench, FakeRoom) {
        let service = FakeService(), bench = SessionBench(service: service), room = FakeRoom(snapshot)
        await bench.connect()
        await bench.enter(room, service: service)
        await bench.settle()
        return (bench, room)
    }

    private func connections(_ bench: SessionBench) -> [String] { bench.views.compactMap { $0["connection"]?.string } }

    // MARK: Entering and leaving

    func testJoiningAndLeaving() async {
        let (bench, room) = await joined()
        XCTAssertEqual(bench.app.values.dropFirst(), [.entering(true), .entered(.fixture(), created: false), .entering(false)])
        XCTAssertEqual(connections(bench), ["solo", "joining", "connected"])
        let sessions = bench.views.compactMap { $0["session"]?.string }
        XCTAssertEqual(sessions[0], sessions[1])
        XCTAssertNotEqual(sessions[1], sessions[2])

        await bench.session.leaveRoom()
        await bench.settle()
        XCTAssertEqual(room.calls, ["leave"])
        XCTAssertEqual(bench.app.values.last, .left(reason: nil, last: .fixture()))
        XCTAssertEqual(connections(bench).last, "solo")
        XCTAssertNil(bench.views.last?["leaveReason"])
        XCTAssertFalse(sessions.contains(bench.views.last?["session"]?.string ?? ""))
        await bench.close()
    }

    func testTheRoomGoesOnWithAnotherGame() async throws {
        let (bench, room) = await joined()
        let next = FakeRoom(.fixture(version: 3))
        room.state.withLock { $0.move = RoomMove(game: "tide", version: 9, link: next) }
        try await bench.session.switchGame(to: "tide")
        XCTAssertEqual(room.calls, ["switch tide"])
        room.change {
            $0.status = .closed
            $0.reason = "game_changed"
            $0.keepsVoice = true
        }
        await bench.settle()
        guard case .left("game_changed", let last?) = bench.app.values.last else { return XCTFail("The room did not end here") }
        XCTAssertTrue(last.keepsVoice)
        XCTAssertEqual(connections(bench).last, "connected", "The old page never shows a world to play alone in")

        let move = try await bench.session.followRoom()
        XCTAssertEqual([move.game, String(move.version)], ["tide", "9"])
        await bench.close()
        XCTAssertEqual(room.calls, ["switch tide", "follow"], "The old seat moved, so nobody leaves it")

        // The next game starts inside the room.
        let other = SessionBench(game: PlayGame(id: "tide", version: 9, title: "Tide", online: true))
        let isIn = await other.session.take(move.link)
        XCTAssertTrue(isIn)
        await other.connect()
        await other.settle()
        XCTAssertEqual(connections(other), ["connected"])
        XCTAssertEqual(other.app.values.first, .entered(.fixture(version: 3), created: false))
        await other.close()
        XCTAssertEqual(next.calls, ["leave"])
    }

    func testARoomThatCannotBeUsedIsGivenBack() async {
        let (bench, _) = await joined()
        let second = FakeRoom(.fixture())
        let isIn = await bench.session.take(second)
        XCTAssertFalse(isIn)
        await bench.wait { second.calls == ["leave"] }
        await assertCode("offline") { try await bench.session.followRoom() }
        await bench.close()
    }

    /// What a game may know about the player alone: whether an account plays openly, and a nickname.
    func testHowThePlayerShowsUpAfterARoom() async {
        func profile(_ bench: SessionBench) -> String? {
            bench.views.last.map { "\($0["soloProfile"]!.raw.text) \($0["names"]!.raw.text.contains("Mira"))" }
        }
        for (hasAccount, me, before, after) in [
            (true, RoomMember(id: "me"), "true false", "true false"),
            (true, RoomMember(id: "me", anonymous: true, guestName: "Mira"), "true false", "false true"),
            (false, RoomMember(id: "me", guest: true, guestName: "Mira"), "false false", "false true"),
            (false, RoomMember(id: "me", guest: true), "false false", "false false"),
            // The service never sends a nickname with a public profile. If it did, the game would not see it.
            (true, RoomMember(id: "me", guestName: "Mira"), "true false", "true false"),
        ] {
            let service = FakeService(hasAccount: hasAccount), bench = SessionBench(service: service)
            await bench.connect()
            XCTAssertEqual(profile(bench), before)
            var room = RoomSnapshot.fixture()
            room.members[0] = me
            await bench.enter(FakeRoom(room), service: service)
            await bench.settle()
            XCTAssertNil(bench.views.last?["soloProfile"])
            let name = me.nickname ?? (me.guest ? "Guest ME" : "Player ME")
            XCTAssertEqual(bench.views.last?["names"]?["me"]?.string, name)
            await bench.session.leaveRoom()
            await bench.settle()
            XCTAssertEqual(profile(bench), after)
            await bench.close()
        }
    }

    /// The game means the room when it saves now. Its solo progress must not get that.
    /// Everybody has a name from the start, and the real one once the profiles are there.
    func testNamesOfPlayers() async {
        var room = RoomSnapshot.fixture()
        room.members = [RoomMember(id: "me"), RoomMember(id: "seat-lina"), RoomMember(id: "seat-0b2c", guest: true),
                        RoomMember(id: "seat-77aa", anonymous: true, guestName: "Mira"), RoomMember(id: "seat-9d1e", anonymous: true)]
        let (bench, _) = await joined(room)
        func names(_ view: JSONValue?) -> [String?] { room.members.map { view?["names"]?[$0.id]?.string } }
        XCTAssertEqual(names(bench.views.last), ["Player ME", "Player LINA", "Guest 0B2C", "Mira", "Anonymous 9D1E"])

        // Nobody's profile is told on, whatever the app hands over.
        var known = SeatNames(profiles: ["seat-lina": "Lina", "seat-0b2c": "Omar", "seat-77aa": "Noor"], own: "Dana")
        await bench.session.setNames(known)
        await bench.settle()
        XCTAssertEqual(names(bench.views.last), ["Dana", "Lina", "Guest 0B2C", "Mira", "Anonymous 9D1E"])

        // The same names again, or one for somebody who is not here, are no news.
        let count = bench.views.count
        known.profiles["elsewhere"] = "Zoe"
        await bench.session.setNames(known)
        await bench.settle()
        XCTAssertEqual(bench.views.count, count)

        await bench.session.leaveRoom()
        await bench.settle()
        let alone = bench.views.last
        XCTAssertEqual(alone?["names"]?[alone?["self"]?.string ?? ""]?.string, "Dana")
        await bench.close()
    }

    func testNothingIsSavedOnTheWayIntoARoom() async {
        let service = FakeService(), bench = SessionBench(service: service, save: json("1")), room = FakeRoom(.fixture())
        let gate = Locked<CheckedContinuation<Void, Never>?>(nil)
        service.entrance.withLock { $0 = { _ in
            await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } }
            return room
        } }
        await bench.connect()
        let entering = Task { await bench.session.joinRoom("room", RoomJoinOptions()) }
        await bench.wait("asked") { gate.withLock { $0 } != nil }
        await bench.settle()
        XCTAssertEqual(bench.views.last?["connected"], .bool(false))
        for (id, type) in [(1, "save"), (2, "event")] {
            let answer = await bench.command(id, type, #"{"data":2}"#, extra: #","version":0"#)
            XCTAssertEqual(answer, #"{"type":"ack","id":\#(id),"error":"joining"}"#)
        }
        // Reading documents goes on.
        let list = await bench.command(3, "storage", #"{"op":"list"}"#)
        XCTAssertFalse(list?.contains("error") ?? true)
        gate.withLock { $0 }?.resume()
        await entering.value
        await bench.settle()
        XCTAssertTrue(bench.solo.writes.values.isEmpty)
        XCTAssertEqual(room.calls, [])
        await bench.close()
    }

    func testTheRoomEndsByItself() async {
        let (bench, room) = await joined()
        room.change {
            $0.status = .closed
            $0.reason = "host_timeout"
        }
        await bench.wait("left") { await bench.session.currentRoom() == nil }
        await bench.settle()
        guard case .left(let reason, let last)? = bench.app.values.last else { return XCTFail("no left event") }
        XCTAssertEqual(reason, "host_timeout")
        XCTAssertEqual(last?.status, .closed)
        XCTAssertEqual(bench.views.last?["leaveReason"]?.string, "host_timeout")
        await bench.close()
    }

    func testANewRoomCanStartFromTheSoloSave() async {
        let service = FakeService()
        let game = PlayGame(id: "moss", title: "Moss", online: true, roomStartsFromSolo: true)
        let bench = SessionBench(game: game, service: service, save: json(#"{"level":3}"#))
        await bench.connect()
        let room = FakeRoom(.fixture())
        // The stream still holds the empty room from before the save arrived.
        room.say(.snapshot(.fixture()))
        room.state.withLock {
            $0.onSetState = { room in room.change { $0.state = RawJSON(trusted: #"{"level":3}"#); $0.version = 1 } }
        }
        await bench.enter(room, creating: true, service: service)
        room.change { $0.version = 2 }
        await bench.wait("version 2") { await bench.session.currentRoom()?.version == 2 }
        await bench.settle()
        XCTAssertEqual(room.calls, [#"state {"level":3} -"#])
        let online = bench.views.filter { $0["online"] == .bool(true) }
        XCTAssertEqual(online.map { $0["version"] }, [.number(1), .number(2)], "the game never sees the empty world")
        XCTAssertEqual(online.first?["data"]?.raw.text, #"{"level":3}"#)
        await bench.close()

        // Somebody else's room keeps its own world.
        let other = FakeRoom(.fixture()), guest = SessionBench(game: game, service: service, save: json("1"))
        await guest.enter(other, service: service)
        XCTAssertEqual(other.calls, [])
        await guest.close()
    }

    func testWaitingFailingAndCancelling() async {
        let service = FakeService(), bench = SessionBench(service: service)
        await bench.connect()
        service.entrance.withLock { $0 = { progress in
            progress(.queue(position: 3))
            progress(.queue(position: 2))
            throw PlayError("room_full", status: 409)
        } }
        await bench.session.createRoom(RoomOptions())
        await bench.settle()
        XCTAssertEqual(bench.app.values.dropFirst(), [
            .entering(true), .waiting(.queue(position: 3)), .waiting(.queue(position: 2)),
            .entryFailed(PlayError("room_full", status: 409)), .entering(false),
        ])
        XCTAssertEqual(connections(bench), ["solo", "joining", "solo"])

        // The room answers although nobody waits any more: the seat is given back.
        let late = FakeRoom(.fixture()), started = Recorder<@Sendable (RoomWait) -> Void>()
        let gate = Locked<CheckedContinuation<Void, Never>?>(nil)
        service.entrance.withLock { $0 = { progress in
            await withCheckedContinuation { continuation in
                gate.withLock { $0 = continuation }
                started.append(progress)
            }
            return late
        } }
        let count = bench.app.values.count
        let entering = Task { await bench.session.joinRoom("room", RoomJoinOptions()) }
        await bench.wait("asked") { !started.values.isEmpty }
        await bench.session.joinRoom("second", RoomJoinOptions())
        await bench.session.cancelEntry()
        started.values[0](.queue(position: 1))
        gate.withLock { $0 }?.resume()
        await entering.value
        await bench.wait("seat returned") { late.calls == ["leave"] }
        await bench.settle()
        XCTAssertEqual(bench.app.values.dropFirst(count), [.entering(true), .entering(false)])
        XCTAssertEqual(started.values.count, 1)
        let room = await bench.session.currentRoom()
        XCTAssertNil(room)
        await bench.close()
    }

    func testLeavingWhileEnteringGivesTheSeatBack() async {
        for closing in [false, true] {
            let service = FakeService(), bench = SessionBench(service: service), late = FakeRoom(.fixture())
            let gate = Locked<CheckedContinuation<Void, Never>?>(nil)
            service.entrance.withLock { $0 = { _ in
                await withCheckedContinuation { continuation in gate.withLock { $0 = continuation } }
                return late
            } }
            await bench.connect()
            let entering = Task { await bench.session.createRoom(RoomOptions()) }
            await bench.wait("asked") { gate.withLock { $0 } != nil }
            if closing {
                await bench.close()
            } else {
                await bench.session.leaveRoom()
                await bench.settle()
            }
            let views = bench.views.count
            gate.withLock { $0 }?.resume()
            await entering.value
            await bench.wait("seat returned") { late.calls == ["leave"] }
            let room = await bench.session.currentRoom()
            XCTAssertNil(room)
            XCTAssertEqual(bench.views.count, views)
            XCTAssertFalse(bench.app.values.contains { if case .entered = $0 { true } else { false } })
            if !closing {
                XCTAssertEqual(connections(bench), ["solo", "joining", "solo"])
                await bench.close()
            }
        }
    }

    func testTheRoomEndsDuringACommand() async {
        let (bench, room) = await joined()
        let old = await bench.session.sessionID
        room.state.withLock { $0.isHolding = true; $0.refusal = PlayError("kicked") }
        await bench.post(1, "event", #"{"data":1}"#)
        await bench.wait("sent") { room.calls.count == 1 }
        room.change { $0.status = .closed; $0.reason = "kicked" }
        await bench.wait("left") { await bench.session.currentRoom() == nil }
        // On its way before the page knew.
        bench.session.receive(#"{"id":2,"type":"save","session":"\#(old)","payload":1,"version":0}"#, gesture: false)
        let late = await bench.answer(2)
        XCTAssertEqual(late, #"{"type":"ack","id":2,"error":"session_changed"}"#, "a save for the room is not a solo save")
        room.answer()
        let ended = await bench.answer(1)
        XCTAssertEqual(ended, #"{"type":"ack","id":1,"error":"kicked"}"#)
        XCTAssertEqual(bench.solo.writes.values, [])
        await bench.close()
    }

    func testNothingOfAnEarlierRoomReachesTheNext() async {
        let service = FakeService(), bench = SessionBench(service: service)
        let first = FakeRoom(.fixture()), second = FakeRoom(.fixture(host: "other"))
        await bench.connect()
        await bench.enter(first, service: service)
        await bench.session.leaveRoom()
        service.entrance.withLock { $0 = { _ in second } }
        await bench.session.joinRoom("second", RoomJoinOptions())
        let count = await bench.settle().count
        first.say(.event(from: "other", name: "play", data: json("1"), isPrivate: false))
        first.change { $0.version = 7 }
        second.say(.event(from: "other", name: "play", data: json("2"), isPrivate: false))
        await bench.wait("event") { bench.messages.count > count }
        await bench.settle()
        XCTAssertEqual(Array(bench.messages[count...]), [#"{"type":"event","from":"other","payload":2}"#])
        let version = await bench.session.currentRoom()?.version
        XCTAssertEqual(version, 0)
        await bench.close()
    }

    func testAPageReplacedInItsSleepStartsClean() async {
        let (bench, room) = await joined()
        await bench.session.setPageSuspended(true)
        room.state.withLock { $0.isHolding = true }
        await bench.post(1, "event", #"{"data":1}"#)
        await bench.wait("sent") { room.calls.count == 1 }
        room.say(.event(from: "other", name: "play", data: json("1"), isPrivate: false))
        room.change { $0.version = 1 }
        await bench.wait("version 1") { await bench.session.currentRoom()?.version == 1 }
        let count = bench.messages.count
        await bench.session.pageLost()
        await bench.session.pageConnected()
        room.answer()
        room.say(.event(from: "other", name: "play", data: json("2"), isPrivate: false))
        room.change { $0.version = 2 }
        await bench.wait("version 2") { await bench.session.currentRoom()?.version == 2 }
        XCTAssertEqual(bench.messages.count, count)
        await bench.session.setPageSuspended(false)
        await bench.wait("caught up") { bench.messages.count >= count + 2 }
        XCTAssertEqual(bench.messages.count, count + 2)
        XCTAssertEqual(bench.views.last?["version"], .number(2))
        XCTAssertEqual(bench.messages.last, #"{"type":"event","from":"other","payload":2}"#)
        await bench.close()
    }

    func testARoomWithoutAPageAndAPageThatComesBack() async {
        let service = FakeService(), bench = SessionBench(service: service), room = FakeRoom(.fixture(host: "other"))
        await bench.enter(room, service: service)
        room.say(.event(from: "other", name: "play", data: json("1"), isPrivate: false))
        XCTAssertEqual(bench.messages, [])
        await bench.connect()
        XCTAssertEqual(connections(bench), ["connected"])
        await bench.session.pageLost()
        room.change { $0.version = 4 }
        await bench.wait("version 4") { await bench.session.currentRoom()?.version == 4 }
        await bench.session.pageConnected()
        await bench.wait("fresh view") { bench.views.count == 2 }
        XCTAssertEqual(bench.views.last?["version"], .number(4))
        XCTAssertEqual(room.calls, [])
        await bench.close()
        XCTAssertEqual(room.calls, ["leave"])
    }

    // MARK: From the room

    func testWhatTheRoomSaysReachesTheGame() async {
        let (bench, room) = await joined()
        let session = await bench.session.sessionID, count = bench.messages.count
        room.say(.event(from: "other", name: "play", data: json(#"{"b":1.0,"a":2}"#), isPrivate: true))
        room.say(.event(from: "me", name: "play", data: json("1"), isPrivate: false))
        room.say(.event(from: "other", name: "secret", data: json("1"), isPrivate: false))
        room.say(.signal(from: "other", name: "play", data: json("[1]")))
        room.say(.signal(from: "me", name: "play", data: json("1")))
        room.say(.signal(from: "other", name: "sync.car", data: json("2")))
        room.say(.signal(from: "other", name: "syncopate", data: json("2")))
        room.say(.data(RoomDataChange(collection: "coats", key: "k", revision: nil)))
        let message = RoomChatMessage(id: "1", from: "me", text: "hi", target: .room)
        room.say(.chat(message))
        room.say(.release(ReleaseNotice(version: 4)))
        await bench.wait("release") { bench.app.values.last == .release(ReleaseNotice(version: 4)) }
        let messages = await bench.settle()
        XCTAssertEqual(Array(messages[count...]), [
            #"{"type":"event","from":"other","payload":{"b":1.0,"a":2}}"#,
            #"{"type":"signal","from":"other","payload":[1]}"#,
            #"{"type":"sync","session":"\#(session)","from":"other","name":"car","payload":2}"#,
            #"{"type":"data","session":"\#(session)","payload":{"collection":"coats","key":"k","revision":null}}"#,
        ])
        XCTAssertEqual(bench.app.values.suffix(2), [.chat(message), .release(ReleaseNotice(version: 4))])
        await bench.close()
    }

    func testTheAppSeesEveryChangeAndTheGameOnlyItsOwn() async {
        let (bench, room) = await joined()
        let views = bench.views.count
        room.change { $0.members[1].muted = true }
        room.change { $0.listing.locked = true }
        room.change { $0.version = 1 }
        room.change { $0.status = .reconnecting }
        // After a restart of the room's server the world may be an older one.
        room.change { $0.status = .connected; $0.version = 0 }
        await bench.wait("five changes") { bench.app.values.filter { if case .room = $0 { true } else { false } }.count == 5 }
        await bench.settle()
        XCTAssertEqual(bench.views.count, views + 3)
        XCTAssertEqual(bench.views.last?["version"], .number(0))
        await bench.close()
    }

    func testASleepingPageWakesUpWithTheNewestState() async {
        let (bench, room) = await joined()
        let count = bench.messages.count
        await bench.session.setPageSuspended(true)
        for version in 1 ... 3 { room.change { $0.version = version } }
        room.say(.signal(from: "other", name: "play", data: json("1")))
        room.say(.event(from: "other", name: "play", data: json(#""e""#), isPrivate: false))
        room.say(.signal(from: "other", name: "play", data: json("2")))
        room.say(.release(ReleaseNotice(version: 4)))
        await bench.wait("release") { bench.app.values.last == .release(ReleaseNotice(version: 4)) }
        XCTAssertEqual(bench.messages.count, count)
        await bench.session.setPageSuspended(false)
        await bench.settle()
        let caughtUp = Array(bench.messages[count...])
        XCTAssertEqual(caughtUp.count, 3)
        XCTAssertTrue(caughtUp[0].contains(#""version":3"#))
        XCTAssertEqual(Array(caughtUp.dropFirst()), [
            #"{"type":"event","from":"other","payload":"e"}"#, #"{"type":"signal","from":"other","payload":2}"#,
        ])
        await bench.close()
    }

    // MARK: To the room

    func testEventsKeepTheirOrderAndDoNotWaitForEachOther() async {
        let (bench, room) = await joined()
        room.state.withLock { $0.isHolding = true }
        for id in 1 ... 20 { await bench.post(id, "event", #"{"data":\#(id)}"#) }
        await bench.wait("all sent") { room.calls.count == 20 }
        XCTAssertEqual(room.calls, (1 ... 20).map { "send play \($0) -" })
        XCTAssertFalse(bench.messages.contains { $0.contains(#""ack""#) })
        room.answer()
        let last = await bench.answer(20)
        XCTAssertEqual(last, #"{"type":"ack","id":20}"#)
        await bench.close()
    }

    func testReceiversOfAnEvent() async {
        let audience = RoomAudience(group: RoomGroup(id: "red", label: "Red"), scope: "s1")
        let (bench, room) = await joined(.fixture(audience: audience))
        let cases: [(String, String?)] = [
            (#"{"data":1,"to":null}"#, nil), (#"{"data":2,"to":""}"#, nil), (#"{"data":3,"to":"other"}"#, nil),
            (#"{"data":4,"to":"@group","groupScope":"s1"}"#, nil),
            (#"{"data":5,"to":"@group","groupScope":"s0"}"#, "group_changed"), (#"{"data":6,"to":"@group"}"#, "group_changed"),
            (#"{"to":"other"}"#, "invalid_event"), ("null", "invalid_event"), (#"{"data":1,"to":{}}"#, "invalid_event"),
            (#"{"data":1,"to":"\#(String(repeating: "x", count: 65))"}"#, "invalid_event"),
        ]
        for (index, (payload, code)) in cases.enumerated() {
            let answer = await bench.command(index + 1, "event", payload)
            XCTAssertEqual(answer, #"{"type":"ack","id":\#(index + 1)\#(code.map { #","error":"\#($0)""# } ?? "")}"#, payload)
        }
        XCTAssertEqual(room.calls, ["send play 1 -", "send play 2 -", "send play 3 other", "send play 4 @group:s1"])
        await bench.close()
    }

    func testOnlyTheHostSavesTheWorld() async {
        let (guest, other) = await joined(.fixture(host: "other", version: 3))
        let refused = await guest.command(1, "save", "1", extra: #","version":3"#)
        XCTAssertEqual(refused, #"{"type":"ack","id":1,"error":"host_only"}"#)
        XCTAssertEqual(other.calls, [])
        await guest.close()

        let (bench, room) = await joined(.fixture(version: 3))
        let saved = await bench.command(1, "save", #"{"z":1}"#, extra: #","version":3"#)
        XCTAssertEqual(saved, #"{"type":"ack","id":1}"#)
        room.state.withLock { $0.refusal = PlayError("stale_version") }
        let stale = await bench.command(2, "save", "2", extra: #","version":2"#)
        XCTAssertEqual(stale, #"{"type":"ack","id":2,"error":"stale_version"}"#)
        room.state.withLock { $0.refusal = PlayError("Token abc for maya@example.com") }
        let odd = await bench.command(3, "save", "3", extra: #","version":3"#)
        XCTAssertEqual(odd, #"{"type":"ack","id":3,"error":"unavailable"}"#)
        XCTAssertEqual(room.calls, [#"state {"z":1} 3"#, "state 2 2", "state 3 3"])
        XCTAssertEqual(bench.solo.writes.values, [])
        await bench.close()
    }

    func testMovement() async {
        let audience = RoomAudience(scope: "s1")
        let (bench, room) = await joined(.fixture(audience: audience))
        let session = await bench.session.sessionID
        func move(_ type: String, _ fields: String, session: String) {
            bench.time.withLock { $0 += 1000 }
            bench.session.receive(#"{"type":"\#(type)","session":"\#(session)",\#(fields)}"#, gesture: false)
        }
        move("signal", #""payload":{"x":1}"#, session: session)
        await bench.settle()
        move("sync", #""name":"car","payload":[1.5]"#, session: session)
        await bench.settle()
        move("signal", #""payload":2,"to":"@group","groupScope":"s1""#, session: session)
        await bench.settle()
        for fields in [#""payload":3,"to":"@group","groupScope":"s0""#, #""payload":3,"to":"other""#, #""none":1"#] {
            move("signal", fields, session: session)
        }
        for name in ["1car", "", "a b", String(repeating: "n", count: 60)] {
            move("sync", #""name":"\#(name)","payload":3"#, session: session)
        }
        move("signal", #""payload":4"#, session: "old")
        await bench.settle()
        await bench.wait("three calls") { room.calls.count == 3 }
        XCTAssertEqual(room.calls, [#"signal play {"x":1}"#, "sync sync.car [1.5]", "signal play 2 group"])

        // A burst in one frame is cut to four.
        for index in 0 ..< 10 {
            bench.session.receive(#"{"type":"signal","session":"\#(session)","payload":\#(index)}"#, gesture: false)
        }
        await bench.settle()
        await bench.wait("burst") { room.calls.count >= 7 }
        XCTAssertEqual(room.calls.count, 7)
        await bench.close()
    }

    func testPositionsAreCleanedAndSpaced() async {
        let (bench, _) = await joined()
        let session = await bench.session.sessionID, count = bench.app.values.count
        func place(_ positions: String, after: Double) async {
            bench.time.withLock { $0 += after }
            bench.session.receive(#"{"type":"positions","session":"\#(session)","positions":\#(positions)}"#, gesture: false)
        }
        await place(#"{"me":[1,2],"other":[1,2,3],"stranger":[1,1]}"#, after: 1000)
        await place(#"{"me":[9,9]}"#, after: 0)
        await bench.settle()
        await place(#"{"me":[1,2,3,4],"other":[5,null]}"#, after: 80)
        await bench.settle()
        await place(#""far""#, after: 80)
        await bench.settle()
        await place(#"{"me":[3,4,5,6],"other":[-1e2,0]}"#, after: 80)
        await bench.settle()
        XCTAssertEqual(Array(bench.app.values[count...]), [
            .positions(["me": [1, 2], "other": [1, 2, 3]]), .positions(["other": [-100, 0]]),
        ])
        await bench.close()
    }

    func testProfileOfAPlayerInTheRoom() async {
        let (bench, _) = await joined()
        let session = await bench.session.sessionID, count = bench.app.values.count
        for seat in ["other", "stranger"] {
            bench.session.receive(#"{"type":"profile","session":"\#(session)","seat":"\#(seat)"}"#, gesture: true)
        }
        await bench.settle()
        XCTAssertEqual(Array(bench.app.values[count...]), [.panel(.profile(seat: "other"))])
        await bench.close()
    }

    func testTheAppTalksToTheRoom() async throws {
        let (bench, room) = await joined()
        try await bench.session.perform(.lock(true))
        try await bench.session.chat("hi", to: .group)
        await bench.session.reconnectNow()
        XCTAssertEqual(room.calls, ["perform lock(true)", "chat hi", "reconnect"])
        await bench.close()
    }
}
