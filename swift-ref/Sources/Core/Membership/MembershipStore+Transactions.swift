import Foundation

extension MembershipStore {
    enum Delivery: Equatable {
        case granted
        /// The server has it already, or its time is over.
        case finished
        /// Kept, and tried again.
        case waiting
        case refused
        /// Belongs to somebody else, or nobody is signed in any more.
        case left
    }

    /// Everything StoreKit still holds, once per start and return.
    func reconcile() async {
        guard member != nil else { return }
        for purchase in await shop.open() { await deliver(purchase) }
    }

    /// A renewal, an approval, or a purchase that was interrupted.
    func arrived(_ purchase: PlanPurchase) async {
        if purchase.receipt.buyer == member { setApproval(nil) }
        await deliver(purchase, celebrates: hasSettled)
        await refreshRenewal()
    }

    /// Hands a transaction to the server and finishes it only when the plan is there.
    /// - Parameters:
    ///   - celebrates: a first activation shows the welcome.
    ///   - isAsked: the member bought or restores it now, so earlier answers do not count.
    ///   - attempt: counts from 0 within one trigger.
    @discardableResult
    func deliver(_ purchase: PlanPurchase, celebrates: Bool = false, isAsked: Bool = false, attempt: Int = 0) async -> Delivery {
        let receipt = purchase.receipt
        guard let member else { return .left }
        if finished.contains(receipt.id), !isAsked { return .finished }
        let handling = MembershipRules.handling(of: receipt, status: status.value,
                                                accepted: isAsked ? [] : memory?.accepted ?? [], member: member, now: now())
        switch handling {
        case .leave:
            return .left
        case .finish:
            await finish(purchase)
            return .finished
        case .send:
            guard isAsked || !refused.contains(receipt.id) else { return .refused }
        }

        guard sending.insert(receipt.id).inserted else { return .waiting }
        defer { sending.remove(receipt.id) }
        retries.removeValue(forKey: receipt.id)?.cancel()
        let before = status.value
        let isNews = !hasPlus || (before?.tier == .plus && receipt.plan.tier == .creator)
        // A renewal goes unnoticed. Somebody who paid and has nothing yet has to know.
        if isNews {
            verifyingSince = verifyingSince ?? now()
            waitingFor = receipt.plan.tier
        }

        switch await send(purchase, attempt: attempt) {
        case .granted:
            guard self.member == member else { return .left }
            await finish(purchase)
            keep(receipt)
            if MembershipMath.isGuest(receipt.buyer) { guestOwner = account }
            notice = nil
            verifyingSince = nil
            if celebrates, isNews, before != nil { welcome = tier }
            return .granted
        case .otherAccount: return refuse(receipt, .otherAccount, isAsked)
        case .testPurchase: return refuse(receipt, .testPurchase, isAsked)
        case .rejected, .checkStatus: return refuse(receipt, .rejected, isAsked)
        case .signedOut:
            verifyingSince = nil
            return .left
        case .retry(let delay):
            guard self.member == member else { return .left }
            if let delay { tryAgain(purchase, after: delay, celebrates, isAsked, attempt + 1) }
            return .waiting
        }
    }

    private func send(_ purchase: PlanPurchase, attempt: Int) async -> MembershipRules.Answer {
        // Paid is paid: the request goes on when the screen that started it is gone.
        let request = Task { [api] in try await api.subscriptions.apple(signedTransaction: purchase.signed) }
        do {
            return MembershipRules.answer(try await take { try await request.value }, to: purchase.receipt)
        } catch is CancellationError {
            return .signedOut
        } catch {
            let answer = MembershipRules.answer(httpStatus: (error as? APIError)?.httpStatus ?? 0, to: purchase.receipt, attempt: attempt)
            guard answer == .checkStatus else { return answer }
            // A newer state exists. When the plan is there, all is well.
            guard let status = try? await confirm() else { return .retry(after: attempt < 4 ? 5 : nil) }
            return MembershipRules.answer(status, to: purchase.receipt)
        }
    }

    private func tryAgain(_ purchase: PlanPurchase, after delay: TimeInterval, _ celebrates: Bool, _ isAsked: Bool, _ attempt: Int) {
        let id = purchase.receipt.id
        retries[id] = Task { [weak self, sleep] in
            guard (try? await sleep(delay)) != nil, !Task.isCancelled else { return }
            // No longer a waiting attempt, so that delivering does not cancel this very task.
            self?.retries[id] = nil
            await self?.deliver(purchase, celebrates: celebrates, isAsked: isAsked, attempt: attempt)
        }
    }

    private func refuse(_ receipt: AppleReceipt, _ reason: Notice, _ isAsked: Bool) -> Delivery {
        refused.insert(receipt.id)
        verifyingSince = nil
        // An old purchase of somebody else on this phone is no news for this member. One without a name could be theirs.
        if isAsked || receipt.buyer == member || MembershipMath.isGuest(receipt.buyer) { notice = reason }
        return .refused
    }

    func finish(_ purchase: PlanPurchase) async {
        guard finished.insert(purchase.receipt.id).inserted else { return }
        await purchase.finish()
    }

    private func keep(_ receipt: AppleReceipt) {
        guard let memory else { return }
        memory.accepted = memory.accepted.union([receipt.id])
    }
}
