import Foundation
import OnvoPlay

/// Who is in a room and what is allowed there, as its host or moderator sees it. It has no
/// name and no capacity: keep the listing beside it.
struct RoomRoster: Decodable, Sendable {
    let hostId: String
    let members: [RoomMember]
    let creatorCountry: String?
    let allowedCountries: [String]
    let policy: RoomPolicy
    let rates: RoomRates
    let channels: RoomChannels
    let audience: RoomAudience
    let chat: Bool
    let voice: Bool
    let voiceAvailable: Bool
    let locked: Bool
    let listed: Bool
    let requiresApproval: Bool
    /// Only for people who may admit.
    let requests: [RoomJoinRequest]?
    /// Seats. Only for the host.
    let banned: [String]?
}
