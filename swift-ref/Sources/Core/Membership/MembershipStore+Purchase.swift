import Foundation

extension MembershipStore {
    enum Restored: Equatable {
        case restored
        case nothing
        case failed
        case cancelled
        /// A card on the screen says what happened.
        case explained
    }

    // MARK: Buying

    /// Asks the server and the App Store first, so nobody pays twice or for a plan the server
    /// would refuse. Returns what went wrong, or nil when it went well, was cancelled, or a card
    /// on the screen explains it.
    func buy(_ plan: MembershipPlan) async -> ShopProblem? {
        if isGuest { return await buyAsGuest(plan) }
        guard activity == .idle, verifyingSince == nil, let member else { return nil }
        activity = .buying
        notice = nil
        defer { activity = .idle }
        let gate: MembershipRules.Gate
        do {
            gate = try await self.gate(plan, member)
        } catch {
            return (error as? APIError)?.rawCode == "network_error" ? .offline : .failed
        }
        guard self.member == member else { return nil }
        switch gate {
        case .buy: return await pay(plan, member)
        case .link:
            let own = await newest(of: member)
            guard let own else { return .failed }
            // Told as an activation, because for the member it is one.
            activity = .idle
            await deliver(own, celebrates: true, isAsked: true)
        case .alreadyMember: break
        case .unavailable: return .unavailable
        case .cancelOrder, .webPayment: notice = .webPayment
        case .webPlan(let until): notice = .webPlan(until: until)
        case .otherAccount: notice = .otherAccount
        case .otherAccountBefore: notice = .otherAccountBefore
        }
        return nil
    }

    private func gate(_ plan: MembershipPlan, _ member: UUID) async throws -> MembershipRules.Gate {
        let history = await shop.history(), owner = MembershipMath.accountToken(userID: guestOwner)
        let gate = MembershipRules.gate(plan, status: try await confirm(), history: history, member: member, guestOwner: owner, now: now())
        guard case .cancelOrder(let order) = gate else { return gate }
        // Paid in the meantime, or the payment service does not answer: then it may still go through.
        guard (try? await take { try await self.api.subscriptions.cancelCheckout(order: order) }) != nil else { return .webPayment }
        return MembershipRules.gate(plan, status: try await confirm(), history: history, member: member, guestOwner: owner, now: now())
    }

    private func pay(_ plan: MembershipPlan, _ member: UUID) async -> ShopProblem? {
        do {
            switch try await shop.buy(plan, for: member) {
            case .paid(let purchase):
                activity = .idle
                setApproval(nil)
                await deliver(purchase, celebrates: true, isAsked: true)
                await refreshRenewal()
            case .unverified: notice = .rejected
            case .pending: if self.member == member { setApproval(plan) }
            case .cancelled: break
            }
            return nil
        } catch {
            let problem = error as? ShopProblem ?? .failed
            return problem == .cancelled ? nil : problem
        }
    }

    // MARK: Restoring

    func restore() async -> Restored {
        if isGuest { return await restoreAsGuest() }
        guard activity == .idle, member != nil else { return .cancelled }
        activity = .restoring
        defer { activity = .idle }
        await refresh()
        if let found = await relink() { return found }
        // Only now, because this can ask for the password.
        do {
            try await shop.sync()
        } catch {
            return error as? ShopProblem == .cancelled ? .cancelled : .failed
        }
        return await relink() ?? .nothing
    }

    /// Nil when this Apple Account has nothing that runs.
    private func relink() async -> Restored? {
        guard let member else { return .cancelled }
        guard let own = await newest(of: member) else {
            guard await shop.open().contains(where: { $0.receipt.isCurrent(at: now()) }) else { return nil }
            notice = .otherAccount
            return .explained
        }
        switch await deliver(own, isAsked: true) {
        case .granted, .finished:
            await refreshRenewal()
            return .restored
        case .waiting, .refused: return .explained
        case .left: return .cancelled
        }
    }

    /// The running purchase of this member, also from before they had an account. Very old ones do not say whose they are.
    private func newest(of member: UUID) async -> PlanPurchase? {
        await shop.open()
            .filter { $0.receipt.isCurrent(at: now()) && ($0.receipt.buyer == nil || $0.receipt.buyer == member || MembershipMath.isGuest($0.receipt.buyer)) }
            .max { ($0.receipt.expires ?? .distantPast) < ($1.receipt.expires ?? .distantPast) }
    }

    // MARK: Payments that wait

    /// Asks again about whatever is on its way: a purchase here, or an order on the web.
    func checkAgain() async {
        guard activity == .idle, !isGuest else { return }
        activity = .checking
        defer { activity = .idle }
        if verifyingSince != nil {
            await refresh()
            await reconcile()
        } else {
            await syncWeb()
        }
    }

    /// Also after a visit to the billing page.
    func syncWeb() async {
        do {
            try await take { try await self.api.subscriptions.sync() }
            notice = nil
        } catch {
            if APIError.shown(error) != nil { notice = .billingDown }
        }
    }

    /// The page to manage a web plan, or nil with a card that says why not.
    func billingPage() async -> URL? {
        do {
            guard let url = try await api.subscriptions.portal(), url.scheme == "https" else { throw APIError.transport(URLError(.badURL)) }
            return url
        } catch {
            if APIError.shown(error) != nil { notice = .billingDown }
            return nil
        }
    }
}
