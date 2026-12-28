import Foundation

/// ONVO Plus and Creator.
struct SubscriptionsAPI: Sendable {
    let client: APIClient

    enum Plan: String, Encodable, Sendable { case monthly = "plus_monthly", annual = "plus_annual" }

    func status() async throws -> MembershipStatus { try await client.request(.get("subscriptions/me")) }

    /// Hands a signed App Store transaction to the server, which checks it with Apple. Finish
    /// the transaction only after this answers.
    @discardableResult
    func apple(signedTransaction: String) async throws -> MembershipStatus {
        try await client.request(.post("subscriptions/apple", body: ["signed_transaction": signedTransaction]))
    }

    /// Asks the payment provider again. `order` names an order on the web.
    @discardableResult
    func sync(order: String? = nil) async throws -> MembershipStatus {
        try await client.request(.post("subscriptions/sync", query: ["order": order]))
    }

    /// The page to manage a subscription that was bought on the web.
    func portal() async throws -> URL? {
        let answer: LinkResponse = try await client.request(.post("subscriptions/portal"))
        return URL(string: answer.url)
    }

    /// Buying on the web. The App Store allows a link to it only where its rules say so.
    func checkout(_ plan: Plan) async throws -> URL? {
        let answer: LinkResponse = try await client.request(.post("subscriptions/checkout", body: ["plan": plan]))
        return URL(string: answer.url)
    }

    @discardableResult
    func cancelCheckout(order: String) async throws -> MembershipStatus {
        try await client.request(.post("subscriptions/checkout/cancel", body: ["order": order]))
    }
}
