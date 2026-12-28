import Foundation

/// One plan with its App Store price.
struct PlanOffer: Identifiable, Sendable {
    let plan: MembershipPlan
    let price: Decimal
    /// As the App Store writes it. This is the amount that is billed.
    let displayPrice: String
    /// Another amount in the same currency and format.
    let text: @Sendable (_ amount: Decimal, _ roundsUp: Bool) -> String

    var id: MembershipPlan { plan }

    /// What a year costs per month, never understated.
    var perMonth: String? { plan.period == .annual ? text(price / 12, true) : nil }
}

/// The prices side by side.
struct PlanPrices: Sendable {
    let offers: [PlanOffer]

    init(_ offers: [PlanOffer]) { self.offers = offers }

    var tiers: [Membership] { [.plus, .creator].filter { tier in offers.contains { $0.plan.tier == tier } } }

    func offer(_ tier: Membership, _ period: MembershipPlan.Period) -> PlanOffer? {
        offers.first { $0.plan.tier == tier && $0.plan.period == period }
    }

    func periods(of tier: Membership) -> [MembershipPlan.Period] {
        MembershipPlan.Period.allCases.filter { offer(tier, $0) != nil }
    }

    /// What a year saves, in percent. Nil when it saves nothing.
    func discount(of tier: Membership) -> Int? { savings(tier)?.percent }

    private func savings(_ tier: Membership) -> (amount: Decimal, percent: Int)? {
        guard let monthly = offer(tier, .monthly), let annual = offer(tier, .annual) else { return nil }
        return MembershipMath.yearlySavings(monthly: monthly.price, annual: annual.price)
    }
}
