import XCTest
@testable import OnvoPlay

/// Native players and one on the JavaScript SDK in rooms of a real service.
final class PlayServiceTests: XCTestCase {
    private struct Table {
        let host: LiveSeat, friend: LiveSeat
        let hostID: String, friendID: String, peerID: String
        var room: String { host.room.id }
    }

    private let everyone = RoomOptions(name: "Native tests", capacity: 6, listed: false,
                                       channels: RoomChannels(direct: true))

    /// A native host, a native member and another member on the JavaScript SDK.
    private func table(_ stack: IntegrationStack) async throws -> (Table, host: LivePlayer, friend: LivePlayer) {
        let (hosting, joining) = (try stack.player("host"), try stack.player("friend"))
        let host = try await hosting.create(everyone)
        let friend = try await joining.join(host.room.id)
        let peer = try await stack.peer.join(host.room.id)
        await host.waitFor("three players") { $0.connectedPlayers == 3 }
        let table = Table(host: host, friend: friend, hostID: await host.room.snapshot().selfID,
                          friendID: await friend.room.snapshot().selfID, peerID: try XCTUnwrap(peer["selfId"]?.string))
        return (table, hosting, joining)
    }

    private func end(_ table: Table) async {
        try? await table.host.room.perform(.end)
        await eventually("the room to end everywhere") { table.host.log.ended && table.friend.log.ended }
    }

    func testEventsSignalsAndChatReachEverySeat() async throws {
        let stack = try IntegrationStack()
        let (table, _, _) = try await table(stack)
        let payload = RawJSON(trusted: #"{"z":1,"a":[0.1,"é😀\ud83d"],"b":null}"#)

        try await table.host.room.send("play", payload, to: nil)
        await table.friend.waitFor(.event(from: table.hostID, name: "play", data: payload, isPrivate: false))
        try await stack.peer.waitFor(#"{"type":"event","from":"\#(table.hostID)","name":"play","data":\#(payload),"private":false}"#)
        try await table.friend.room.send("play", RawJSON(1), to: table.peerID)
        try await stack.peer.waitFor(#"{"type":"event","from":"\#(table.friendID)","data":1,"private":true}"#)
        try await stack.peer.call("send", #"["play",\#(payload)]"#)
        for seat in [table.host, table.friend] {
            await seat.waitFor(.event(from: table.peerID, name: "play", data: payload, isPrivate: false))
        }

        // Paced movement in 32 bits, and signals that keep every digit.
        _ = try await table.host.room.sync("sync.pose", RawJSON(trusted: #"{"x":0.1,"on":true}"#), toGroup: false)
        try await stack.peer.waitFor(#"{"type":"signal","from":"\#(table.hostID)","name":"sync.pose","data":{"x":0.10000000149011612,"on":true}}"#)
        _ = try await table.friend.room.signal("exact", RawJSON(trusted: #"{"x":0.1}"#), toGroup: false)
        try await stack.peer.waitFor(#"{"type":"signal","from":"\#(table.friendID)","name":"exact","data":{"x":0.1}}"#)
        for x in 1...20 {
            try await stack.peer.call("sync", #"["sync.pose",{"x":\#(x).5,"on":false}]"#)
            _ = try await table.friend.room.sync("sync.pose", RawJSON(trusted: #"{"x":\#(x).25,"on":false}"#), toGroup: false)
        }
        await table.host.waitFor(.signal(from: table.peerID, name: "sync.pose", data: RawJSON(trusted: #"{"x":20.5,"on":false}"#)))
        await table.host.waitFor(.signal(from: table.friendID, name: "sync.pose", data: RawJSON(trusted: #"{"x":20.25,"on":false}"#)))

        try await table.friend.room.chat("Hello \"room\" 😀", to: .room)
        try await stack.peer.waitFor(#"{"type":"chat","from":"\#(table.friendID)","text":"Hello \"room\" 😀","channel":"room"}"#)
        try await stack.peer.call("chat", #"["Only for you",{"channel":"direct","to":"\#(table.hostID)"}]"#)
        await eventually("a direct message") {
            table.host.log.events.contains { if case .chat(let message) = $0 { message.target == .direct(table.hostID) && message.text == "Only for you" } else { false } }
        }
        XCTAssertFalse(table.friend.log.events.contains { if case .chat(let message) = $0 { message.text == "Only for you" } else { false } })
        await end(table)
    }

    func testStateBelongsToTheHost() async throws {
        let stack = try IntegrationStack()
        let (table, _, _) = try await table(stack)
        let state = RawJSON.object([("z", RawJSON(1)), ("a", RawJSON(String(repeating: "é", count: 4000)))])
        try await table.host.room.setState(state, expecting: nil)
        await table.friend.waitFor("the state") { $0.state == state && $0.version > 0 }
        await assertCode("host_only") { try await table.friend.room.setState(.null, expecting: nil) }
        await assertCode("stale_version") { try await table.host.room.setState(.null, expecting: 0) }

        try await table.host.room.perform(.transfer(member: table.peerID))
        await table.friend.waitFor("the new host") { $0.hostID == table.peerID }
        try await stack.peer.call("setState", #"[{"from":"browser"}]"#)
        await table.host.waitFor("the state of the new host") { $0.state.text == #"{"from":"browser"}"# }
        await assertCode("host_only") { try await table.host.room.perform(.lock(true)) }
        try await stack.peer.call("transferHost", #"["\#(table.hostID)"]"#)
        await table.host.waitFor("the host again") { $0.isHost }
        await end(table)
    }

    func testDocuments() async throws {
        let stack = try IntegrationStack()
        let (table, hosting, _) = try await table(stack)
        // Every player owns one coat, stored under the owner's own ID.
        let owner = try await XCTUnwrapAsync(await table.friend.room.snapshot().me?.ownerId)
        let coats = try await table.friend.room.documents(in: "coats")
        let coat = RawJSON(trusted: #"{"z":"red","a":1}"#)
        let meta = try await coats.set(owner, coat, revision: nil)
        XCTAssertEqual(meta.owner, owner)
        await table.host.waitFor(.data(RoomDataChange(collection: "coats", key: owner, revision: meta.revision)))
        try await stack.peer.waitFor(#"{"type":"data","collection":"coats","key":"\#(owner)"}"#)
        let seen = try await table.host.room.documents(in: "coats").get(owner)
        XCTAssertEqual(try seen.map { try JSONValue($0.value)["z"]?.string }, "red")
        await assertCode("conflict") { try await coats.set(owner, coat, revision: nil) }
        try await coats.delete(owner, revision: meta.revision)
        let gone = try await coats.get(owner)
        XCTAssertNil(gone)

        let saves = try XCTUnwrap(hosting.client.accountDocuments)
        let key = "native-test"
        if let old = try await saves.get(key) { try await saves.delete(key, revision: old.meta.revision) }
        let first = try await saves.set(key, .null, revision: nil)
        let stored = try await saves.get(key)
        XCTAssertEqual(stored?.value, .null)
        let second = try await saves.set(key, coat, revision: first.revision)
        XCTAssertEqual(second.bytes, coat.byteCount)
        await assertCode("conflict") { try await saves.set(key, coat, revision: first.revision) }
        let keys = try await saves.list().map(\.key)
        XCTAssertTrue(keys.contains(key))
        try await saves.delete(key, revision: second.revision)
        let shared = try await hosting.client.sharedDocuments?.list()
        XCTAssertEqual(shared, [])
        await end(table)
    }

    func testModeration() async throws {
        let stack = try IntegrationStack()
        let (table, _, _) = try await table(stack)
        try await table.host.room.perform(.mute(member: table.friendID, true, .text))
        await table.friend.waitFor("the mute") { $0.me?.textMuted == true && !$0.audience.canChat }
        await assertCode("chat_disabled") { try await table.friend.room.chat("hello?", to: .room) }
        try await table.host.room.perform(.moderator(member: table.friendID, true, [.kick]))
        await table.friend.waitFor("the permission") { $0.can(.kick) && !$0.can(.ban) }
        try await table.friend.room.perform(.kick(member: table.peerID))
        await eventually("the JavaScript player to be removed") { (try? await stack.peer.state()["room"]?["reason"]?.string) == "kicked" }
        try await table.host.room.perform(.ban(member: table.friendID))
        await eventually("the ban") { table.friend.log.ended }
        XCTAssertEqual(table.friend.log.snapshots.last?.reason, "banned")
        let again = try stack.player("friend")
        await assertCode("unavailable") { try await again.join(table.room) }
        await table.host.waitFor("the ban list") { !$0.banned.isEmpty }
        try await table.host.room.perform(.end)
    }

    func testABannedGuestCanNotComeBackAsAnother() async throws {
        let stack = try IntegrationStack()
        let host = try await stack.player("host").create(RoomOptions(name: "Native guests", capacity: 4, listed: false))
        let box = PassBox()
        /// Every call is a new start of the app on the device that `box` belongs to.
        func guest(_ box: PassBox) throws -> LivePlayer {
            try LivePlayer(name: nil, token: nil, api: stack.api, guestPass: box.pass())
        }
        let seat = try await guest(box).join(host.room.id)
        let id = await seat.room.snapshot().selfID
        XCTAssertNotNil(box.text)
        try await host.room.perform(.ban(member: id))
        await eventually("the ban") { seat.log.ended }
        await assertCode("unavailable") { try await guest(box).join(host.room.id) }

        // The room is open to everybody else at the same address.
        let other = try await guest(PassBox()).join(host.room.id)
        await other.room.leave()
        try await host.room.perform(.end)
    }

    func testTheHostDecidesWhoComesIn() async throws {
        let stack = try IntegrationStack()
        let host = try await stack.player("host").create(RoomOptions(name: "Native approval", capacity: 4, listed: false, requiresApproval: true))
        for approve in [false, true] {
            let waiting = Locked(false)
            let friend = try stack.player("friend")
            let entry = Task {
                try await friend.join(host.room.id) { step in
                    if case .approval(let expiry) = step { waiting.withLock { $0 = expiry > Date() } }
                }
            }
            await host.waitFor("a request") { !$0.requests.isEmpty }
            await eventually("the notice to wait") { waiting.withLock { $0 } }
            let request = try await XCTUnwrapAsync(await host.room.snapshot().requests.first)
            try await host.room.perform(.decide(request: request.id, approve: approve))
            if approve {
                let seat = try await entry.value
                await seat.waitFor("the seat") { $0.connectedPlayers == 2 }
                await seat.room.leave()
                await eventually("the end of the seat") { seat.log.ended }
                XCTAssertEqual(seat.log.snapshots.last?.reason, "left")
            } else {
                await assertCode("declined") { try await entry.value }
            }
        }
        try await host.room.perform(.end)
        await eventually { host.log.ended }
        XCTAssertEqual(host.log.snapshots.last?.reason, "ended")
    }

    func testALostSocketResumesTheSameSeat() async throws {
        let stack = try IntegrationStack()
        let (table, hosting, joining) = try await table(stack)
        for player in [hosting, joining] { player.sockets.cut() }
        for seat in [table.host, table.friend] {
            await eventually("the seat to come back") { seat.log.statuses.contains(.reconnecting) && seat.log.statuses.last == .connected }
        }
        let back = await table.friend.room.snapshot()
        XCTAssertEqual(back.selfID, table.friendID)
        await table.host.waitFor("everybody") { $0.connectedPlayers == 3 && $0.isHost }
        _ = try await table.friend.room.sync("sync.pose", RawJSON(trusted: #"{"x":2}"#), toGroup: false)
        try await stack.peer.waitFor(#"{"type":"signal","from":"\#(table.friendID)","data":{"x":2}}"#)
        try await stack.peer.call("send", #"["play","still here"]"#)
        await table.host.waitFor(.event(from: table.peerID, name: "play", data: RawJSON("still here"), isPrivate: false))

        // A healthy connection answers the check and stays.
        let changes = table.host.log.statuses.filter { $0 == .reconnecting }.count
        await table.host.room.reconnectNow()
        XCTAssertEqual(table.host.log.statuses.filter { $0 == .reconnecting }.count, changes)
        await end(table)
    }

    func testGroupsKeepToThemselves() async throws {
        let stack = try IntegrationStack()
        let (table, _, _) = try await table(stack)
        let teams = [RoomGroup(id: "red", label: "Red"), RoomGroup(id: "blue", label: "Blue")]
        try await table.host.room.perform(.channels(RoomChannels(groups: teams, chat: .both, voice: .choice)))
        for (member, team) in [(table.hostID, "red"), (table.peerID, "red"), (table.friendID, "blue")] {
            try await table.host.room.perform(.assign(member: member, group: team))
        }
        await table.host.waitFor("the team") { $0.audience.group?.id == "red" && $0.audience.scope != nil }
        try await table.host.room.send("play", RawJSON("plan"), to: "@group")
        try await stack.peer.waitFor(#"{"type":"event","from":"\#(table.hostID)","data":"plan"}"#)
        try await table.host.room.chat("Red only", to: .group)
        try await stack.peer.waitFor(#"{"type":"chat","text":"Red only","channel":"group"}"#)
        _ = try await table.host.room.sync("sync.pose", RawJSON(trusted: #"{"x":3}"#), toGroup: true)
        try await stack.peer.waitFor(#"{"type":"signal","from":"\#(table.hostID)","data":{"x":3}}"#)
        // The friend got everything the server sent before this, and none of it was for red.
        try await table.host.room.send("play", RawJSON("all"), to: nil)
        await table.friend.waitFor(.event(from: table.hostID, name: "play", data: RawJSON("all"), isPrivate: false))
        XCTAssertFalse(table.friend.log.events.contains { event in
            switch event {
            case .event(_, _, let data, _): data != RawJSON("all")
            case .chat, .signal: true
            default: false
            }
        })
        await end(table)
    }

    func testVoiceNeedsAPlusHost() async throws {
        let stack = try IntegrationStack()
        let host = try await stack.player("plus").create(RoomOptions(name: "Native voice", capacity: 2, listed: false, voice: true))
        let access = try await host.room.voiceAccess()
        XCTAssertTrue(access.url.hasPrefix("ws"))
        XCTAssertFalse(access.token.isEmpty)
        try await host.room.perform(.end)

        let free = try await stack.player("host").create(everyone)
        await assertCode("voice_disabled") { try await free.room.voiceAccess() }
        try await free.room.perform(.end)
    }

    func testLobbyAndRefusals() async throws {
        let stack = try IntegrationStack()
        let (hosting, guest) = (try stack.player("host"), try stack.player(nil))
        let me = try await hosting.client.me()
        XCTAssertFalse(me.username.isEmpty)
        let benefits = try await guest.client.benefits()
        XCTAssertGreaterThan(benefits.rates.playerHz, 0)
        await assertCode("forbidden") { try await guest.create(RoomOptions()) }

        let host = try await hosting.create(RoomOptions(name: "Native code", capacity: 2, listed: true, code: "native-1"))
        let listed = try await guest.client.rooms()
        XCTAssertEqual(listed.first { $0.id == host.room.id }?.requiresCode, true)
        let info = try await hosting.client.info(room: host.room.id)
        XCTAssertEqual(info.name, "Native code")
        await assertCode("bad_code") { try await guest.join(host.room.id, RoomJoinOptions(code: "native-2")) }
        let seat = try await guest.join(host.room.id, RoomJoinOptions(code: "native-1"))
        let people = try await host.room.people()
        XCTAssertEqual(people.map(\.profile.username), [me.username], "A guest has no profile")
        await assertCode("full") { try await stack.player("friend").join(host.room.id, RoomJoinOptions(code: "native-1")) }
        await seat.room.leave()
        try await host.room.perform(.end)
        await eventually { host.log.ended }
        await assertCode("unavailable") { try await guest.join(host.room.id) }
    }

    func testTheTransportFollowsAndRemembersNothing() async throws {
        let stack = try IntegrationStack()
        let transport = URLSessionTransport()
        func get(_ path: String) async throws -> HTTPResponse {
            try await transport.send(HTTPRequest(url: stack.peer.address.appendingPathComponent(path), method: "GET"))
        }
        let redirect = try await get("redirect")
        XCTAssertEqual(redirect.status, 302)
        let (first, second) = (try await get("cookies").body, try await get("cookies").body)
        XCTAssertTrue(first.hasPrefix("undefined "), "No cookie comes back")
        XCTAssertNotEqual(first, second, "Nothing comes from a cache")
        await assertThrows(.offline) {
            try await transport.send(HTTPRequest(url: URL(string: "http://127.0.0.1:1/")!, method: "GET"))
        }
    }

    private func XCTUnwrapAsync<Value>(_ value: Value?) async throws -> Value { try XCTUnwrap(value) }
}
