import Foundation
@testable import OnvoPlay

/// Frames and answers in the form the service sends them.
enum Sample {
    static let roomID = "0001aaaaaaaaaaaaaaaa"
    static let me = "11111111111111111111"
    static let other = "22222222222222222222"
    static let scope = "5555aaaaaaaaaaaaaaaa"

    static func member(_ id: String, _ fields: String = "") -> String {
        #"{"id":"\#(id)","country":null,"guest":false,"ownerId":"o","connected":true,"spectator":false,"role":null,"ready":false,"muted":false,"textMuted":false,"voiceMuted":false,"permissions":[],"group":null,"moderator":false\#(fields)}"#
    }

    static func room(id: String = roomID, _ fields: String = "", audience: String = "", me fieldsOfMe: String = "") -> String {
        #"{"id":"\#(id)","name":"Room","capacity":4,"creatorCountry":"US","allowedCountries":[],"occupied":2,"playing":2,"listed":true,"requiresApproval":false,"requiresCode":false,"locked":false,"rates":{"playerHz":30,"roomHz":240,"playerEvents":40,"roomEvents":320},"policy":{"tier":"plus","voiceIncluded":true,"audioBitrate":64000,"warningSeconds":300,"expiresAt":null},"collections":[{"name":"coats","write":"player"},{"name":"plans","write":"group"}],"members":[\#(member(me, fieldsOfMe)),\#(member(other))],"hostId":"\#(me)","chat":true,"voice":true,"voiceAvailable":true,"voiceRevision":3,"channels":{"groups":[],"chat":"room","voice":"room","direct":true},"audience":{"managed":false,"group":null,"scope":null,"roomChat":true,"groupChat":false,"direct":true,"canChat":true,"voice":"room","canSpeak":true,"permissions":["kick"],"rulesOnly":false\#(audience)},"state":{"b":1.0,"a":[]},"version":7\#(fields)}"#
    }

    static func welcome(_ room: String = Sample.room()) -> String {
        #"{"type":"welcome","selfId":"\#(me)","room":\#(room)}"#
    }

    static func ticket(_ ticket: String = "t1", _ fields: String = "") -> String {
        #"{"roomId":"\#(roomID)","ticket":"\#(ticket)","shard":"0001","recoveryMs":60000,"renewAfterMs":3000000\#(fields)}"#
    }
}

/// Where an app keeps the pass of its guest.
final class PassBox: Sendable {
    private let content = Locked<String?>(nil)

    var text: String? { content.withLock { $0 } }
    func put(_ text: String?) { content.withLock { $0 = text } }
    func pass(now: @escaping @Sendable () -> Date = { Date() }) -> GuestPass {
        GuestPass(load: { self.text }, save: put, now: now)
    }
}

final class TestIdentity: PlayIdentity {
    private let state: Locked<(session: String?, token: String?, refreshed: String?, refreshes: Int)>
    let guestPass: GuestPass

    init(session: String? = "s1", token: String? = "account-1", refreshed: String? = "account-2", guestPass: GuestPass = PassBox().pass()) {
        self.guestPass = guestPass
        state = Locked((session, token, refreshed, 0))
    }

    var refreshes: Int { state.withLock { $0.refreshes } }
    func signIn(as session: String?) { state.withLock { $0.session = session } }

    func sessionID() async -> String? { state.withLock { $0.session } }
    func accessToken() async -> String? { state.withLock { $0.token } }
    func refreshAccessToken() async throws -> String? {
        state.withLock { state in
            state.refreshes += 1
            state.token = state.refreshed
            return state.refreshed
        }
    }
}

/// A client whose network, socket and clock belong to the test.
struct Harness {
    let transport = ScriptedTransport()
    let dialer = ScriptedDialer()
    let time = ManualTime()
    let identity: TestIdentity
    let client: PlayClient

    init(session: String? = "s1", identity: TestIdentity? = nil, version: Int? = 4, preview: Bool = false) throws {
        self.identity = identity ?? TestIdentity(session: session)
        client = try PlayClient(game: PlayGame(id: "test", version: version, title: "Test", online: true, isPreview: preview),
                                api: URL(string: "https://test.invalid/v3")!, sessionID: session, identity: self.identity,
                                environment: PlayEnvironment(transport: transport, dialer: dialer, time: time))
        transport.on("account", .data(#"{"token":"grant"}"#, 201))
        transport.on("guest", .data(#"{"token":"guest-grant"}"#, 201))
        transport.on("join", .data(Sample.ticket()))
        transport.on("rooms", .data(Sample.ticket(), 201))
        transport.on("resume", .data(Sample.ticket("t2")))
        dialer.on(ScriptedDialer.welcome())
    }

    func join() async throws -> RoomConnection {
        try await client.join(Sample.roomID, RoomJoinOptions()) { _ in } as! RoomConnection
    }
}
