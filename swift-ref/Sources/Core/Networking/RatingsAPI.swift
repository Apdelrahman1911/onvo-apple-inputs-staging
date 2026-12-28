import Foundation

struct RatingsAPI: Sendable {
    let client: APIClient

    /// 1 to 5, or nil to take the rating back. Creators can not rate their own game.
    func set(_ stars: Int?, game: String) async throws {
        try await client.send(.put("games/\(game)/rating", body: Body(stars: stars)))
    }

    /// Taking it back needs `{"stars":null}`. A synthesized encoder leaves the key out.
    struct Body: Encodable {
        let stars: Int?

        private enum CodingKeys: String, CodingKey { case stars }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(stars, forKey: .stars)
        }
    }
}
