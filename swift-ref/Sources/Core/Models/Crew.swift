import Foundation

/// People around one account, who wear its small logo next to their name. Whoever has Creator can lead one.
struct Crew: Decodable, Sendable, Equatable {
    /// Has Creator, or is a business that ONVO has confirmed.
    let mayLead: Bool
    /// A business. Its gold check and the square picture are always there.
    let verified: Bool
    /// It was started, and others can see it.
    var leads: Bool
    /// The gold crest next to the name.
    var crown: Bool
    var square: Bool
    let limit: Int
    var members: [Author]
    /// Those who have not answered yet.
    var invites: [Author]
    /// Who leads the crew that this account is in.
    var home: Author?
    /// Leaders who wait for an answer of this account.
    var invitations: [Author]

    private enum CodingKeys: String, CodingKey { case mayLead, verified, leads, crown, square, limit, members, invites, home, invitations }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mayLead = c.read(.mayLead, or: false)
        verified = c.read(.verified, or: false)
        leads = c.read(.leads, or: false)
        crown = c.read(.crown, or: false)
        square = c.read(.square, or: false)
        limit = c.read(.limit, or: 50)
        members = c.readList(.members)
        invites = c.readList(.invites)
        home = c.read(.home)
        invitations = c.readList(.invitations)
    }
}

extension Author {
    /// A plan of their own, which somebody in a crew needs.
    var hasPlan: Bool { membershipBadge != nil || badges.contains("crew") }
}
