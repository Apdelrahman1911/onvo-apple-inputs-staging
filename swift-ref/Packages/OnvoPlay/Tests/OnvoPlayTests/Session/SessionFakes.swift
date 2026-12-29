import Foundation
import XCTest
@testable import OnvoPlay

/// A room that records what it is asked and says what the test wants. An actor, like the real
/// one: that is what keeps the game's messages in order.
actor FakeRoom: RoomLink {
    struct State {
        var room: RoomSnapshot
        var calls: [String] = []
        /// The answer to the next commands. Nil accepts them.
        var refusal: PlayError?
        /// While set, commands wait for `answer()`.
        var isHolding = false
        var held: [CheckedContinuation<Void, Never>] = []
        var documents: FakeDocuments
        /// Where the room went when its game changed.
        var move: RoomMove?
        /// The room's own echo of a new world, or nil when it does not answer with one.
        var onSetState: (@Sendable (FakeRoom) -> Void)?
    }

    nonisolated let id: String
    nonisolated let events: AsyncStream<RoomEvent>
    private let output: AsyncStream<RoomEvent>.Continuation
    nonisolated let state: Locked<State>

    init(_ room: RoomSnapshot, documents: FakeDocuments = FakeDocuments(name: "room")) {
        id = room.id
        (events, output) = AsyncStream.makeStream()
        state = Locked(State(room: room, documents: documents))
    }

    nonisolated var calls: [String] { state.withLock { $0.calls } }

    nonisolated func say(_ event: RoomEvent) { output.yield(event) }

    nonisolated func change(_ edit: (inout RoomSnapshot) -> Void) {
        let room = state.withLock { edit(&$0.room); return $0.room }
        output.yield(.snapshot(room))
    }

    nonisolated func answer() {
        let held = state.withLock { state in
            defer { state.held = [] }
            state.isHolding = false
            return state.held
        }
        for continuation in held { continuation.resume() }
    }

    private func record(_ call: String) async throws {
        await withCheckedContinuation { continuation in
            let waits = state.withLock {
                $0.calls.append(call)
                if $0.isHolding { $0.held.append(continuation) }
                return $0.isHolding
            }
            if !waits { continuation.resume() }
        }
        if let refusal = state.withLock({ $0.refusal }) { throw refusal }
    }

    func snapshot() async -> RoomSnapshot { state.withLock { $0.room } }
    func perform(_ command: RoomCommand) async throws { try await record("perform \(command)") }
    func chat(_ text: String, to target: RoomChatTarget, reply: String?) async throws { try await record("chat \(text)") }
    func react(_ emoji: String?, to message: String, in target: RoomChatTarget) async throws { try await record("react \(emoji ?? "-") \(message)") }
    func send(_ name: String, _ data: RawJSON, to: String?) async throws { try await record("send \(name) \(data) \(to ?? "-")") }
    func setState(_ new: RawJSON, expecting version: Int?) async throws {
        try await record("state \(new) \(version.map(String.init) ?? "-")")
        state.withLock { $0.onSetState }?(self)
    }
    func signal(_ name: String, _ data: RawJSON, toGroup: Bool) async throws -> Bool {
        try await record("signal \(name) \(data)\(toGroup ? " group" : "")")
        return true
    }
    func sync(_ name: String, _ data: RawJSON, toGroup: Bool) async throws -> Bool {
        try await record("sync \(name) \(data)\(toGroup ? " group" : "")")
        return true
    }
    func documents(in collection: String) async throws -> any DocumentStore { state.withLock { $0.documents } }
    func voiceAccess() async throws -> RoomVoiceAccess { throw PlayError("voice_unavailable") }
    func people() async throws -> [RoomSeatProfile] { [] }
    func switchGame(to game: String) async throws { try await record("switch \(game)") }
    func follow() async throws -> RoomMove {
        try await record("follow")
        guard let move = state.withLock({ $0.move }) else { throw PlayError.offline }
        return move
    }
    func reconnectNow() async { try? await record("reconnect") }
    func leave() async { try? await record("leave") }
}

/// Documents that answer with fixed data, or fail, or wait.
final class FakeDocuments: DocumentStore {
    let name: String
    let calls = Recorder<String>()
    let failure = Locked<(any Error)?>(nil)
    private let gate = Locked<(isClosed: Bool, waiting: [CheckedContinuation<Void, Never>])>((false, []))
    static let meta = DocumentMeta(key: "map", revision: "308996c1-67b6-487a-bed3-f2bc676182c1", bytes: 1, updatedAt: "now")

    init(name: String) { self.name = name }

    func hold() { gate.withLock { $0.isClosed = true } }
    func release() {
        let waiting = gate.withLock { gate in
            defer { gate = (false, []) }
            return gate.waiting
        }
        for continuation in waiting { continuation.resume() }
    }

    private func record(_ call: String) async throws {
        calls.append("\(name) \(call)")
        await withCheckedContinuation { continuation in
            let waits = gate.withLock {
                if $0.isClosed { $0.waiting.append(continuation) }
                return $0.isClosed
            }
            if !waits { continuation.resume() }
        }
        if let failure = failure.withLock({ $0 }) { throw failure }
    }

    func list() async throws -> [DocumentMeta] {
        try await record("list")
        return [Self.meta]
    }
    func get(_ key: String) async throws -> StoredDocument? {
        try await record("get \(key)")
        return key == "map" ? StoredDocument(meta: Self.meta, value: .null) : nil
    }
    func set(_ key: String, _ value: RawJSON, revision: String?) async throws -> DocumentMeta {
        try await record("set \(key) \(value) \(revision ?? "new")")
        return Self.meta
    }
    func delete(_ key: String, revision: String) async throws { try await record("delete \(key)") }
}

final class FakeSolo: SoloSaveStore {
    let saved: Locked<RawJSON?>
    let writes = Recorder<String>()

    init(_ save: RawJSON?) { saved = Locked(save) }

    func load() async -> RawJSON? { saved.withLock { $0 } }
    func store(_ save: RawJSON) async {
        saved.withLock { $0 = save }
        writes.append(save.text)
    }
    func clear() async {
        saved.withLock { $0 = nil }
        writes.append("clear")
    }
}

final class FakeService: PlayService {
    typealias Entrance = @Sendable (@escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink

    let hasAccount: Bool
    let account = FakeDocuments(name: "account")
    let shared = FakeDocuments(name: "shared")
    let entrance: Locked<Entrance>

    init(hasAccount: Bool = true, entrance: @escaping Entrance = { _ in throw PlayError("unavailable") }) {
        self.hasAccount = hasAccount
        self.entrance = Locked(entrance)
    }

    var accountDocuments: (any DocumentStore)? { hasAccount ? account : nil }
    var sharedDocuments: (any DocumentStore)? { shared }
    func me() async throws -> RoomPerson { throw PlayError.offline }
    func rooms() async throws -> [RoomListing] { [] }
    func benefits() async throws -> RoomBenefits { throw PlayError.offline }
    func info(room: String) async throws -> RoomListing { throw PlayError.offline }
    func create(_ options: RoomOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink {
        try await entrance.withLock { $0 }(progress)
    }
    func join(_ room: String, _ options: RoomJoinOptions, progress: @escaping @Sendable (RoomWait) -> Void) async throws -> any RoomLink {
        try await entrance.withLock { $0 }(progress)
    }
}

extension RoomSnapshot {
    /// Seat `me` in a room with one other player.
    static func fixture(host: String = "me", state: RawJSON = .null, version: Int = 0,
                        audience: RoomAudience = RoomAudience()) -> RoomSnapshot {
        RoomSnapshot(
            listing: RoomListing(id: "room", name: "Room", capacity: 4, occupied: 2, playing: 2),
            collections: [RoomCollection(name: "coats", write: .player), RoomCollection(name: "plans", write: .group)],
            audience: audience, hostID: host, members: [RoomMember(id: "me"), RoomMember(id: "other")],
            state: state, version: version, selfID: "me"
        )
    }
}

/// A session with a page and an app that write down everything they receive.
final class SessionBench: Sendable {
    let session: GameSession
    let page = Recorder<String>()
    let app = Recorder<SessionEvent>()
    private let appMarkers = Recorder<String>()
    let device = FakeDocuments(name: "device")
    let solo: FakeSolo
    let time = Locked(1000.0)
    private let nextID = Locked(0)
    private let tasks = Locked<[Task<Void, Never>]>([])

    init(game: PlayGame = PlayGame(id: "moss", title: "Moss", online: true), service: FakeService? = FakeService(),
         device other: (any DocumentStore)? = nil, save: RawJSON? = nil) {
        solo = FakeSolo(save)
        session = GameSession(game: game, service: service, device: other ?? device, solo: solo, now: { [time] in time.withLock { $0 } },
                              makeID: { [nextID] in "id-\(nextID.withLock { $0 += 1; return $0 })" })
        tasks.withLock {
            $0 = [
                Task { [session, page] in for await message in session.page { page.append(message) } },
                Task { [session, app, appMarkers] in
                    for await event in session.events {
                        if case .panel(.profile(let seat)) = event, seat.hasPrefix("marker") { appMarkers.append(seat) } else { app.append(event) }
                    }
                },
            ]
        }
    }

    /// Waits for something other tasks do. Fails the test instead of hanging.
    func wait(_ what: String = "", file: StaticString = #filePath, line: UInt = #line, _ condition: @Sendable () async -> Bool) async {
        for _ in 0 ..< 5000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(1))
        }
        XCTFail("never happened: \(what)", file: file, line: line)
    }

    func connect(ready: String = #"{"type":"ready","hasLook":false,"graphics":[]}"#, line: UInt = #line) async {
        await session.pageConnected()
        session.receive(ready, gesture: false)
        await wait("ready", line: line) { self.app.values.contains { if case .ready = $0 { true } else { false } } }
        await settle(line: line)
    }

    /// Everything sent so far has been handled and has arrived. An unknown command makes a good marker.
    @discardableResult
    func settle(line: UInt = #line) async -> [String] {
        let id = nextID.withLock { $0 += 1; return $0 + 1_000_000 }
        session.receive(#"{"id":\#(id),"type":"marker"}"#, gesture: false)
        let marker = #"{"type":"ack","id":\#(id),"error":"session_changed"}"#
        await wait("marker", line: line) { self.page.values.contains(marker) }
        session.output.yield(.panel(.profile(seat: "marker \(id)")))
        await wait("app marker", line: line) { self.appMarkers.values.contains("marker \(id)") }
        // Only now, because the clock must not move under a message that still waits.
        time.withLock { $0 += 1000 }
        return messages
    }

    /// What the page received, without the markers.
    var messages: [String] { page.values.filter { !$0.contains(#""id":100"#) } }
    var views: [JSONValue] {
        messages.compactMap { try? JSONValue(parsing: $0) }.filter { $0["type"]?.string == "view" }.compactMap { $0["payload"] }
    }

    func answer(_ id: Int, line: UInt = #line) async -> String? {
        let start = #"{"type":"ack","id":\#(id),"#, plain = #"{"type":"ack","id":\#(id)}"#
        await wait("answer \(id)", line: line) { self.messages.contains { $0.hasPrefix(start) || $0 == plain } }
        return messages.last { $0.hasPrefix(start) || $0 == plain }
    }

    /// Sends a command in the current session and returns the answer.
    func command(_ id: Int, _ type: String, _ payload: String?, extra: String = "", line: UInt = #line) async -> String? {
        await post(id, type, payload, extra: extra)
        return await answer(id, line: line)
    }

    func post(_ id: Int, _ type: String, _ payload: String?, extra: String = "") async {
        let body = payload.map { #","payload":\#($0)"# } ?? ""
        session.receive(#"{"id":\#(id),"type":"\#(type)","session":"\#(await session.sessionID)"\#(body)\#(extra)}"#, gesture: false)
    }

    /// Enters the room as its creator or as a guest of it.
    func enter(_ room: FakeRoom, creating: Bool = false, service: FakeService, line: UInt = #line) async {
        service.entrance.withLock { $0 = { _ in room } }
        if creating { await session.createRoom(RoomOptions()) } else { await session.joinRoom("room", RoomJoinOptions()) }
        await wait("entered", line: line) { self.app.values.contains { if case .entered = $0 { true } else { false } } }
    }

    func close() async {
        await session.close()
        for task in tasks.withLock({ $0 }) { await task.value }
    }
}
