import Foundation

/// What the membership needs from the App Store. StoreKit stays behind it, so buying, restoring
/// and linking run in plain tests.
@MainActor
protocol PlanShop: AnyObject {
    /// False when purchases are switched off on this device.
    var allowsPurchases: Bool { get }
    /// ISO 3166 alpha-3, such as "USA".
    func country() async -> String?
    /// Plans without a product in this country are left out.
    func offers(for plans: Set<MembershipPlan>) async throws -> [PlanOffer]
    /// Every purchase of our products this Apple Account ever made.
    func history() async -> [AppleReceipt]
    /// What is active now or was never finished. Each transaction once.
    func open() async -> [PlanPurchase]
    /// Renewals, approvals and purchases that finish later.
    func updates() -> AsyncStream<PlanPurchase>
    /// The country or the state of a subscription changed.
    func changes() -> AsyncStream<Void>
    /// - Parameter member: nil for whatever this Apple Account pays.
    func renewal(of member: UUID?) async -> PlanRenewal?
    func buy(_ plan: MembershipPlan, for member: UUID) async throws -> PurchaseOutcome
    /// Asks Apple again. This can show the password prompt.
    func sync() async throws
    func manage() async throws
    func refund(_ transaction: UInt64) async throws
}

enum ShopProblem: Error, Equatable {
    case offline, region, notAllowed, cancelled, failed
    /// The server sells nothing at the moment.
    case unavailable
}

enum PurchaseOutcome {
    case paid(PlanPurchase)
    /// StoreKit could not check the signature. Such a purchase is neither sent nor finished.
    case unverified
    /// Waits for a parent or for the bank.
    case pending
    case cancelled
}

/// One transaction whose signature StoreKit has checked.
struct PlanPurchase: Sendable {
    let receipt: AppleReceipt
    /// For the server only. Never log it.
    let signed: String
    let finish: @Sendable () async -> Void
}

/// What only the App Store knows about the running subscription.
struct PlanRenewal: Equatable, Sendable {
    enum Trouble: Equatable, Sendable {
        /// Apple keeps trying, and the plan stays until then.
        case grace(until: Date?)
        case retry
    }

    let plan: MembershipPlan
    let renews: Bool
    /// The plan after the next renewal.
    let next: MembershipPlan?
    let trouble: Trouble?
    let transaction: UInt64
}

enum AppStoreProducts {
    /// The products in App Store Connect. `Product.products(for:)` leaves unknown ids out, and the
    /// server decides what is for sale.
    static let ids: [MembershipPlan: String] = [
        .plusMonthly: "me.onvo.ONVO.Monthly",
        .plusAnnual: "me.onvo.ONVO.Annual",
        .creatorMonthly: "me.onvo.ONVO.Creator.Monthly",
        .creatorAnnual: "me.onvo.ONVO.Creator.Annual",
    ]

    static func plan(for id: String) -> MembershipPlan? { ids.first { $0.value == id }?.key }
}
