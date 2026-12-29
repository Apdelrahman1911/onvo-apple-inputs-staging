import Foundation

/// The facts about one App Store transaction that decide what happens to it.
/// StoreKit types stay outside, so these rules run in plain unit tests.
struct AppleReceipt: Equatable, Sendable {
    enum Store: Sendable { case production, sandbox, xcode }
    let id: UInt64
    let plan: MembershipPlan
    /// `appAccountToken`: the ONVO member who bought it, or a token that names nobody, see
    /// `MembershipMath.guestToken`. Nil on purchases from very old builds.
    let buyer: UUID?
    let expires: Date?
    /// Refunded, revoked, or replaced by an upgrade.
    let ended: Bool
    let store: Store

    func isCurrent(at now: Date) -> Bool { !ended && (expires ?? .distantPast) > now }
}

enum MembershipRules {
    // MARK: Before the App Store sheet

    enum Gate: Equatable, Sendable {
        case buy
        /// Apple already charges this member and the server does not know yet. Link it, never sell it again.
        case link
        /// An unpaid web checkout is open. Cancel this order, load the status, then ask again.
        case cancelOrder(String)
        case alreadyMember
        case unavailable
        /// A web payment for this account may still go through.
        case webPayment
        /// Plus is billed on the web. Creator can be bought here once it ends.
        case webPlan(until: Date?)
        /// This Apple Account pays for another ONVO account right now.
        case otherAccount
        /// It did in the past, and the server would refuse the new purchase after Apple charged for it.
        case otherAccountBefore
    }

    /// - Parameters:
    ///   - status: must be fresh.
    ///   - history: every transaction of our products in `Transaction.all`.
    ///   - guestOwner: the member who took over what was bought on this device without an account, if one did.
    static func gate(_ plan: MembershipPlan, status: MembershipStatus, history: [AppleReceipt],
                     member: UUID, guestOwner: UUID? = nil, now: Date = Date()) -> Gate {
        if let tier = status.tier {
            guard tier == .plus, plan.tier == .creator else { return .alreadyMember }
            guard status.provider == "apple" else { return .webPlan(until: status.currentPeriodEnd) }
        } else if history.contains(where: { $0.isCurrent(at: now) && ($0.buyer == member || MembershipMath.isGuest($0.buyer)) }) {
            return .link
        }
        guard status.sellablePlans.contains(plan) else { return .unavailable }
        if let checkout = status.checkout {
            if checkout.blocksPurchase { return .webPayment }
            if checkout.state == "open" { return checkout.order.map(Gate.cancelOrder) ?? .webPayment }
        }
        let others = history.filter {
            if MembershipMath.isGuest($0.buyer) { return guestOwner != nil && guestOwner != member }
            return $0.buyer != nil && $0.buyer != member
        }
        if others.contains(where: { $0.isCurrent(at: now) }) { return .otherAccount }
        return others.isEmpty || status.appleRelink ? .buy : .otherAccountBefore
    }

    // MARK: A verified transaction from StoreKit

    enum Handling: Equatable, Sendable {
        case send
        /// The server has it, or there is nothing left to grant.
        case finish
        /// Bought for another ONVO account. Neither post it nor finish it.
        case leave
    }

    /// `accepted` holds the transaction ids the server already granted to this member on this device.
    static func handling(of receipt: AppleReceipt, status: MembershipStatus?, accepted: Set<UInt64>,
                         member: UUID, now: Date = Date()) -> Handling {
        // Posting an ended period makes the server revoke the plan, so it never leaves the device.
        guard receipt.isCurrent(at: now), let expires = receipt.expires else { return .finish }
        // What somebody bought before they had an account comes along with them.
        if let buyer = receipt.buyer, buyer != member, !MembershipMath.isGuest(buyer) { return .leave }
        if accepted.contains(receipt.id) { return .finish }
        if let status, status.plusActive, status.provider == "apple", status.plan == receipt.plan,
           let end = status.currentPeriodEnd, end.addingTimeInterval(1) >= expires { return .finish }
        return .send
    }

    // MARK: The answer of POST subscriptions/apple

    enum Answer: Equatable, Sendable {
        /// Finish the transaction, remember its id, show the plan.
        case granted
        case otherAccount
        /// A Sandbox or Xcode purchase that this server does not accept.
        case testPurchase
        /// Load the status. Finish when it is active, otherwise treat it as rejected.
        case checkStatus
        case rejected
        case signedOut
        /// Nil means stop here and wait for the next trigger.
        case retry(after: TimeInterval?)
    }

    static func answer(_ status: MembershipStatus, to receipt: AppleReceipt) -> Answer {
        guard let tier = status.tier else { return .rejected }
        // An answer with the old tier means the change is not applied yet. Keep the transaction.
        return tier == .plus && receipt.plan.tier == .creator ? .retry(after: nil) : .granted
    }

    /// `attempt` counts from 0 within one trigger. Pass 0 for `httpStatus` when there was no answer.
    static func answer(httpStatus: Int, to receipt: AppleReceipt, attempt: Int) -> Answer {
        switch httpStatus {
        case 401: return .signedOut
        case 403: return .otherAccount
        case 409: return .checkStatus
        case 429: return .retry(after: attempt < 4 ? 60 : nil)
        case 400 where receipt.store != .production: return .testPurchase
        case 400..<500: return .rejected
        default: return .retry(after: attempt < 4 ? [2, 5, 15, 60][attempt] : nil)
        }
    }
}
