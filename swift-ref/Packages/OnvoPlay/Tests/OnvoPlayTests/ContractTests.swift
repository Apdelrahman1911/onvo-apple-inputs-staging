import XCTest
@testable import OnvoPlay

final class ContractTests: XCTestCase {
    func testHostHoldsEveryPermission() {
        let listing = RoomListing(id: "r", name: "Room", capacity: 4, occupied: 1, playing: 1)
        let room = RoomSnapshot(listing: listing, hostID: "a", members: [RoomMember(id: "a")], selfID: "a")
        XCTAssertTrue(room.can(.kick))
        XCTAssertEqual(room.connectedPlayers, 1)
    }
}
