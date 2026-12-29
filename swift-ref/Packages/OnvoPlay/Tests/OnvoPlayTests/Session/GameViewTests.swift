import XCTest
@testable import OnvoPlay

final class GameViewTests: XCTestCase {
    /// What the browser player's session tells a game, recorded by scripts/play-resources.mjs.
    private struct Sample: Decodable {
        let name: String
        let account: Bool
        let selfId: String?
        let room: String?
        let view: String
    }

    func testViewsMatchTheBrowserPlayer() throws {
        let file = try XCTUnwrap(Bundle.module.url(forResource: "Vectors/views", withExtension: "json"))
        let samples = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: file))
        XCTAssertGreaterThan(samples.count, 4)
        XCTAssertTrue(samples.contains { $0.view.contains(#""soloProfile":true"#) } && samples.contains { $0.view.contains(#""names":{"id-1":"#) })
        var isOpen = false, nickname: String?
        let names = SeatNames(profiles: ["a1": "Lina", "d4": "dana"], own: "Lina")
        for (index, sample) in samples.enumerated() {
            if sample.name == "solo" { (isOpen, nickname) = (sample.account, nil) }
            let session = try XCTUnwrap(JSONSlices(sample.view).string("session"))
            func solo(isEntering: Bool = false, leaveReason: String? = nil) -> RawJSON {
                GameView.json(GameView.Solo(session: session, seat: "id-1", isEntering: isEntering, isSignedIn: isOpen,
                                            name: names.name(ofSolo: "id-1", isOpen: isOpen, nickname: nickname),
                                            leaveReason: leaveReason, save: nil, version: 0))
            }
            let view: RawJSON
            if let wire = sample.room {
                let room = try XCTUnwrap(RoomSnapshot(wire: RawJSON(trusted: wire), selfID: sample.selfId ?? ""))
                if sample.name == "room" {
                    let me = try XCTUnwrap(room.me)
                    (isOpen, nickname) = (sample.account && !me.guest && me.anonymous != true, me.nickname)
                }
                view = sample.name == "room" ? GameView.json(room, session: session, names: names) : solo(leaveReason: "kicked")
            } else {
                view = solo(isEntering: sample.name == "entering")
            }
            XCTAssertEqual(view.text, sample.view, "\(index) \(sample.name)")
        }
    }

    func testOnlyPublicSeatsShareGenderAndPrivacyChangesReachTheGame() {
        var room = RoomSnapshot.fixture()
        room.members = [
            RoomMember(id: "me", gender: "female"),
            RoomMember(id: "other", gender: "male"),
            RoomMember(id: "hidden", gender: "male", anonymous: true),
            RoomMember(id: "guest", gender: "female", guest: true),
            RoomMember(id: "unknown", gender: "legacy value")
        ]
        let previous = room
        func view() -> String { GameView.json(room, session: "test", names: SeatNames()).text }
        XCTAssertTrue(view().contains(#""genders":{"me":"female","other":"male"}"#))
        room.members[0].gender = nil
        XCTAssertTrue(GameView.isNews(room, after: previous))
        XCTAssertTrue(view().contains(#""genders":{"other":"male"}"#))
        room.members[1].anonymous = true
        XCTAssertTrue(view().contains(#""genders":{}"#))
    }

    func testOnlyChangesThatMatterReachTheGame() {
        let old = RoomSnapshot.fixture()
        func isNews(_ edit: (inout RoomSnapshot) -> Void) -> Bool {
            var new = old
            edit(&new)
            return GameView.isNews(new, after: old)
        }
        XCTAssertFalse(isNews { _ in })
        XCTAssertFalse(isNews { $0.requests = [RoomJoinRequest(id: "r", member: "m", expiresAt: 1)] })
        XCTAssertFalse(isNews { $0.members[1].muted = true })
        XCTAssertFalse(isNews { $0.members[1].ready = true })
        XCTAssertFalse(isNews { $0.listing.locked = true })
        XCTAssertFalse(isNews { $0.chat = false })
        XCTAssertFalse(isNews { $0.voiceRevision = 5 })
        XCTAssertFalse(isNews { $0.audience.canChat = false })

        XCTAssertTrue(isNews { $0.version = 1 })
        XCTAssertTrue(isNews { $0.status = .reconnecting })
        XCTAssertTrue(isNews { $0.hostID = "other" })
        XCTAssertTrue(isNews { $0.hostReturnAt = 5 })
        XCTAssertTrue(isNews { $0.members.removeLast() })
        XCTAssertTrue(isNews { $0.members[1].connected = false })
        XCTAssertTrue(isNews { $0.members[1].spectator = true })
        XCTAssertTrue(isNews { $0.members[1].country = "EG" })
        XCTAssertTrue(isNews { $0.members[1].gender = "female" })
        XCTAssertTrue(isNews { $0.listing.creatorCountry = "EG" })
        XCTAssertTrue(isNews { $0.members.swapAt(0, 1) })
        XCTAssertTrue(isNews { $0.listing.allowedCountries = ["EG"] })
        XCTAssertTrue(isNews { $0.audience.scope = "s" })
        XCTAssertTrue(isNews { $0.audience.group = RoomGroup(id: "g", label: "G") })
        XCTAssertTrue(isNews { $0.audience.rulesOnly = true })
        XCTAssertTrue(isNews { $0.channels.range = 9 })
    }
}
