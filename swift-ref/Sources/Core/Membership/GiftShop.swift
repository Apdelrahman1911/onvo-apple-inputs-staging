import Foundation

/// What gifts need from the App Store. StoreKit stays behind it, like behind `PlanShop`.
@MainActor
protocol GiftShop: AnyObject {
    /// False when purchases are switched off on this device.
    var allowsPurchases: Bool { get }
    /// - Parameter lengths: in months. Those without a product in this country are left out.
    func prices(for lengths: [Int]) async throws -> [GiftPrice]
    func buy(_ months: Int, order: UUID) async throws -> GiftOutcome
    /// Paid, and not delivered yet.
    func open() async -> [GiftPurchase]
    /// Approvals, and purchases that finish later.
    func updates() -> AsyncStream<GiftPurchase>
}

/// One length of Plus to give, with the price of the App Store.
struct GiftPrice: Identifiable, Equatable, Sendable {
    let months: Int
    let price: Decimal
    let displayPrice: String

    var id: Int { months }

    /// How much less a month costs than in the shortest gift, in percent. Nil when that is nothing to speak of.
    func saving(over shortest: GiftPrice?) -> Int? {
        guard let shortest, shortest.months < months, shortest.price > 0, shortest.months > 0 else { return nil }
        let full = shortest.price / Decimal(shortest.months) * Decimal(months)
        let percent = NSDecimalNumber(decimal: (full - price) / full * 100).doubleValue
        return percent >= 5 ? Int(percent.rounded(.down)) : nil
    }
}

enum GiftOutcome {
    case paid(GiftPurchase)
    /// StoreKit could not check the signature. Such a purchase is neither sent nor finished.
    case unverified
    /// Waits for a parent or for the bank.
    case pending
    case cancelled
}

/// A paid gift whose signature StoreKit has checked.
struct GiftPurchase: Sendable {
    let id: UInt64
    /// The order it pays for.
    let order: UUID
    /// For the server only. Never log it.
    let signed: String
    let finish: @Sendable () async -> Void
}

extension AppStoreProducts {
    /// Consumables, by months.
    static let gifts: [Int: String] = [
        1: "me.onvo.ONVO.Gift.Plus.1",
        3: "me.onvo.ONVO.Gift.Plus.3",
        6: "me.onvo.ONVO.Gift.Plus.6",
        12: "me.onvo.ONVO.Gift.Plus.12",
    ]

    static func giftMonths(for id: String) -> Int? { gifts.first { $0.value == id }?.key }
}
