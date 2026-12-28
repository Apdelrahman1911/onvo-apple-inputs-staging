import Foundation

/// ONVO Plus as a present. A gift is one payment that never renews.
struct GiftsAPI: Sendable {
    let client: APIClient

    /// Whether this account can be given Plus right now. A 404 hides everybody the giver may not see.
    func offer(for account: String) async throws -> GiftOffer {
        try await client.request(.get("subscriptions/gifts/offer/\(account)", query: ["store": "apple"]))
    }

    /// Makes the order before the App Store asks for money. It goes into the purchase, so that a payment
    /// always finds its recipient.
    /// - Parameter request: the same for every try of one wish.
    func reserve(_ months: Int, for account: String, request: UUID) async throws -> UUID {
        struct Body: Encodable { let recipient_id: String, months: Int, request_id: String }
        struct Answer: Decodable { let order: UUID }
        let answer: Answer = try await client.request(.post("subscriptions/gifts/apple", body: Body(
            recipient_id: account, months: months, request_id: request.uuidString.lowercased())))
        return answer.order
    }

    /// Hands over what Apple signed. Safe to repeat. Finish the transaction only after this answers.
    func deliver(_ order: UUID, signedTransaction: String) async throws -> GiftOrder {
        try await client.request(.post("subscriptions/gifts/\(order.uuidString.lowercased())/apple",
                                       body: ["signed_transaction": signedTransaction]))
    }

    /// Gifts to this member that nobody has looked at yet.
    func pending() async throws -> [ReceivedGift] {
        try await client.request(.get("subscriptions/gifts/pending"), as: [Readable<ReceivedGift>].self).compactMap(\.value)
    }

    func gift(_ order: String) async throws -> ReceivedGift {
        try await client.request(.get("subscriptions/gifts/\(order)"))
    }

    /// On every device.
    func seen(_ order: String) async throws {
        try await client.send(.post("subscriptions/gifts/\(order)/seen", body: [String: String]()))
    }
}
