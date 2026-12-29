import Foundation

enum PlanShops {
    /// The App Store, or fixed prices next to the recorded answers of demo mode, where StoreKit
    /// has no products and would ask for an Apple Account.
    @MainActor static func standard() -> any PlanShop {
        #if DEBUG
        if DemoMode.isActive { return DemoShop() }
        #endif
        return AppStoreShop()
    }

    @MainActor static func gifts() -> any GiftShop {
        #if DEBUG
        if DemoMode.isActive { return DemoGiftShop() }
        #endif
        return AppStoreGiftShop()
    }
}

#if DEBUG
@MainActor
final class DemoShop: PlanShop {
    let allowsPurchases = true

    func country() async -> String? { "USA" }

    func offers(for plans: Set<MembershipPlan>) async throws -> [PlanOffer] {
        let prices: [MembershipPlan: Decimal] = [.plusMonthly: 7.99, .plusAnnual: 79.99, .creatorMonthly: 19.99, .creatorAnnual: 199.99]
        return plans.compactMap { plan in
            prices[plan].map { price in
                PlanOffer(plan: plan, price: price, displayPrice: Self.text(price, false), text: Self.text)
            }
        }
    }

    @Sendable nonisolated private static func text(_ amount: Decimal, _ roundsUp: Bool) -> String {
        let style = Decimal.FormatStyle.Currency(code: "USD", locale: Locale(identifier: "en_US"))
        return amount.formatted(roundsUp ? style.rounded(rule: .up) : style)
    }

    func history() async -> [AppleReceipt] { [] }
    func open() async -> [PlanPurchase] { paid.map { [$0] } ?? [] }
    func updates() -> AsyncStream<PlanPurchase> { AsyncStream { _ in } }
    func changes() -> AsyncStream<Void> { AsyncStream { _ in } }
    func renewal(of member: UUID?) async -> PlanRenewal? {
        paid.map { PlanRenewal(plan: $0.receipt.plan, renews: true, next: nil, trouble: nil, transaction: 1) }
    }
    /// A guest can go all the way. For a member the recorded server knows no purchase.
    func buy(_ plan: MembershipPlan, for member: UUID) async throws -> PurchaseOutcome {
        guard MembershipMath.isGuest(member) else { return .cancelled }
        try? await Task.sleep(for: .seconds(1))
        let end = Calendar.current.date(byAdding: plan.period == .annual ? .year : .month, value: 1, to: Date())
        let bought = PlanPurchase(receipt: AppleReceipt(id: 1, plan: plan, buyer: member, expires: end, ended: false, store: .xcode), signed: "demo") {}
        paid = bought
        return .paid(bought)
    }

    private var paid: PlanPurchase?
    func sync() async throws {}
    func manage() async throws {}
    func refund(_ transaction: UInt64) async throws {}
}

@MainActor
private final class DemoGiftShop: GiftShop {
    let allowsPurchases = true

    func prices(for lengths: [Int]) async throws -> [GiftPrice] {
        [GiftPrice(months: 1, price: 7.99, displayPrice: "$7.99"), GiftPrice(months: 3, price: 23.99, displayPrice: "$23.99"),
         GiftPrice(months: 6, price: 47.99, displayPrice: "$47.99"), GiftPrice(months: 12, price: 79.99, displayPrice: "$79.99")]
    }

    func buy(_ months: Int, order: UUID) async throws -> GiftOutcome {
        try? await Task.sleep(for: .seconds(1))
        return .paid(GiftPurchase(id: 1, order: order, signed: "demo") {})
    }

    func open() async -> [GiftPurchase] { [] }
    func updates() -> AsyncStream<GiftPurchase> { AsyncStream { _ in } }
}
#endif
