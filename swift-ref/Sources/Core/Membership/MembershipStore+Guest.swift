import Foundation

/// Subscribing without an account. Nobody has to register to pay. The purchase itself opens an account without
/// a name, an email or a password, so that rooms, voice and the builder work at once, and a login can be added
/// whenever the person likes. Until the server can be reached, the App Store alone proves the plan on this device.
extension MembershipStore {
    enum OpenedAccount: Equatable {
        /// Somebody is signed in now, and another store goes on.
        case opened
        /// The purchase belongs to an account with a login. Its owner has to sign in there.
        case hasLogin
        /// No network, or the server is busy. The next start tries again.
        case later
    }

    /// Like `start` for a member: when the app opens or comes back, and when the plans open.
    ///
    /// Only for somebody who bought or restored something here. On a phone without an Apple Account the mere
    /// question opens the sign-in of the App Store, and nobody who just looks around may see that.
    func startAsGuest() async {
        guard isGuest, asksAppStoreForGuest else { return }
        listenAsGuest()
        await refreshGuestPlan()
        // Not after signing out: whoever left wants to stay out, until they ask for their purchase.
        if waitsForAccount, activity == .idle, let purchase = await guestPurchase() { await open(purchase) }
    }

    /// Everything this Apple Account pays counts, whoever bought it: the person holds the phone.
    func refreshGuestPlan() async {
        let open = await shop.open(), renewal = await shop.renewal(of: nil)
        guard isGuest else { return }
        // Apple keeps the plan running while it tries a failed payment again.
        var grace: UInt64?
        if case .grace(let until) = renewal?.trouble, until.map({ $0 > now() }) ?? true { grace = renewal?.transaction }
        let running = open.filter { $0.receipt.isCurrent(at: now()) || (!$0.receipt.ended && $0.receipt.id == grace) }
        let best = running.max { Self.rank($0.receipt) < Self.rank($1.receipt) }
        if guestPlan != best?.receipt { guestPlan = best?.receipt }
        self.renewal = best == nil ? nil : renewal
        if let tier = guestPlan?.plan.tier, approval.map({ $0.tier == tier }) == true {
            setApproval(nil)
            // Somebody allowed it just now. It gets its account like any other purchase.
            waitsForAccount = true
        }
        // The purchase of a member still has to reach the server. It waits for their next sign-in.
        for purchase in open where MembershipMath.isGuest(purchase.receipt.buyer) { await finish(purchase) }
    }

    private static func rank(_ receipt: AppleReceipt) -> (Int, Date) {
        (receipt.plan.tier == .creator ? 1 : 0, receipt.expires ?? .distantPast)
    }

    /// The running purchase that names nobody. Only such a one can open an account.
    private func guestPurchase() async -> PlanPurchase? {
        await shop.open()
            .filter { $0.receipt.isCurrent(at: now()) && MembershipMath.isGuest($0.receipt.buyer) }
            .max { Self.rank($0.receipt) < Self.rank($1.receipt) }
    }

    @discardableResult
    private func open(_ purchase: PlanPurchase) async -> OpenedAccount {
        waitsForAccount = true
        let answer = await openAccount?(purchase) ?? .later
        if answer != .later { waitsForAccount = false }
        return answer
    }

    func buyAsGuest(_ plan: MembershipPlan) async -> ShopProblem? {
        guard activity == .idle else { return nil }
        activity = .buying
        notice = nil
        defer { activity = .idle }
        asksAppStoreForGuest = true
        listenAsGuest()
        await refreshGuestPlan()
        // Paid already. The page shows it now.
        if let tier, tier == .creator || plan.tier == .plus {
            if let purchase = await guestPurchase(), await open(purchase) == .hasLogin { notice = .otherAccount }
            return nil
        }
        do {
            switch try await shop.buy(plan, for: MembershipMath.guestToken()) {
            case .paid(let purchase):
                setApproval(nil)
                guestPlan = purchase.receipt
                await finish(purchase)
                switch await open(purchase) {
                // The new login greets them.
                case .opened: break
                case .hasLogin: notice = .otherAccount
                case .later:
                    welcome = purchase.receipt.plan.tier
                    await refreshRenewal()
                }
            case .unverified: notice = .rejected
            case .pending: setApproval(plan)
            case .cancelled: break
            }
            return nil
        } catch {
            let problem = error as? ShopProblem ?? .failed
            return problem == .cancelled ? nil : problem
        }
    }

    func restoreAsGuest() async -> Restored {
        guard activity == .idle else { return .cancelled }
        activity = .restoring
        defer { activity = .idle }
        notice = nil
        asksAppStoreForGuest = true
        listenAsGuest()
        await refreshGuestPlan()
        if guestPlan == nil {
            // Only now, because this can ask for the password.
            do {
                try await shop.sync()
            } catch {
                return error as? ShopProblem == .cancelled ? .cancelled : .failed
            }
            await refreshGuestPlan()
        }
        guard guestPlan != nil else { return .nothing }
        if let purchase = await guestPurchase(), await open(purchase) == .hasLogin {
            notice = .otherAccount
            return .explained
        }
        return .restored
    }

    /// The one line below the name of the plan.
    var guestLine: PlanLine? {
        guard let guestPlan, let end = guestPlan.expires else { return nil }
        guard let renewal, renewal.renews else { return .until(end) }
        if let next = renewal.next, next != guestPlan.plan { return .changes(to: next, on: end) }
        return .renews(end)
    }

    private var asksAppStoreForGuest: Bool {
        get { defaults.bool(forKey: "onvo.membership.guestBuys") }
        set { defaults.set(newValue, forKey: "onvo.membership.guestBuys") }
    }

    /// A purchase was paid, and its account could not be opened yet.
    private var waitsForAccount: Bool {
        get { defaults.bool(forKey: "onvo.membership.guestWaits") }
        set { defaults.set(newValue, forKey: "onvo.membership.guestWaits") }
    }

    /// The account that took over what was bought here without one. Another account must not be sold the same
    /// subscription again: Apple would charge for it, and the server would refuse it.
    var guestOwner: String? {
        get { defaults.string(forKey: "onvo.membership.guestOwner") }
        set { defaults.set(newValue, forKey: "onvo.membership.guestOwner") }
    }
}
