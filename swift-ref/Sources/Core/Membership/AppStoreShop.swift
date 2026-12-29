import StoreKit
import UIKit

/// `PlanShop` on StoreKit 2.
@MainActor
final class AppStoreShop: PlanShop {
    private var products: [MembershipPlan: Product] = [:]

    var allowsPurchases: Bool { AppStore.canMakePayments }

    func country() async -> String? { await Storefront.current?.countryCode }

    func offers(for plans: Set<MembershipPlan>) async throws -> [PlanOffer] {
        do {
            for product in try await Product.products(for: plans.compactMap { AppStoreProducts.ids[$0] }) {
                if let plan = AppStoreProducts.plan(for: product.id) { products[plan] = product }
            }
        } catch {
            throw Self.problem(error)
        }
        return plans.compactMap { plan in
            guard let product = products[plan] else { return nil }
            let style = product.priceFormatStyle
            return PlanOffer(plan: plan, price: product.price, displayPrice: product.displayPrice) { amount, roundsUp in
                amount.formatted(roundsUp ? style.rounded(rule: .up) : style)
            }
        }
    }

    // MARK: Transactions

    func history() async -> [AppleReceipt] {
        var receipts: [AppleReceipt] = []
        for await result in StoreKit.Transaction.all {
            if case .verified(let transaction) = result, let receipt = Self.receipt(transaction) { receipts.append(receipt) }
        }
        return receipts
    }

    func open() async -> [PlanPurchase] {
        var purchases: [UInt64: PlanPurchase] = [:]
        for await result in StoreKit.Transaction.currentEntitlements {
            if let purchase = Self.purchase(result) { purchases[purchase.receipt.id] = purchase }
        }
        for await result in StoreKit.Transaction.unfinished {
            if let purchase = Self.purchase(result) { purchases[purchase.receipt.id] = purchase }
        }
        return purchases.values.sorted { $0.receipt.id < $1.receipt.id }
    }

    func updates() -> AsyncStream<PlanPurchase> {
        AsyncStream { stream in
            let task = Task {
                for await result in StoreKit.Transaction.updates {
                    if let purchase = Self.purchase(result) { stream.yield(purchase) }
                }
                stream.finish()
            }
            stream.onTermination = { _ in task.cancel() }
        }
    }

    func changes() -> AsyncStream<Void> {
        AsyncStream { stream in
            let country = Task { for await _ in Storefront.updates { stream.yield() } }
            let plan = Task { for await _ in Product.SubscriptionInfo.Status.updates { stream.yield() } }
            stream.onTermination = { _ in
                country.cancel()
                plan.cancel()
            }
        }
    }

    nonisolated private static func purchase(_ result: VerificationResult<StoreKit.Transaction>) -> PlanPurchase? {
        guard case .verified(let transaction) = result, let receipt = receipt(transaction) else { return nil }
        return PlanPurchase(receipt: receipt, signed: result.jwsRepresentation) { await transaction.finish() }
    }

    nonisolated private static func receipt(_ transaction: StoreKit.Transaction) -> AppleReceipt? {
        guard let plan = AppStoreProducts.plan(for: transaction.productID) else { return nil }
        return AppleReceipt(id: transaction.id, plan: plan, buyer: transaction.appAccountToken,
                            expires: transaction.expirationDate,
                            ended: transaction.revocationDate != nil || transaction.isUpgraded,
                            store: store(transaction.environment))
    }

    nonisolated private static func store(_ environment: AppStore.Environment) -> AppleReceipt.Store {
        switch environment {
        case .production: .production
        case .xcode: .xcode
        default: .sandbox
        }
    }

    // MARK: Renewal

    func renewal(of member: UUID?) async -> PlanRenewal? {
        guard let group = await group(),
              let all = try? await Product.SubscriptionInfo.status(for: group) else { return nil }
        for status in all {
            guard case .verified(let transaction) = status.transaction, case .verified(let info) = status.renewalInfo,
                  member == nil || transaction.appAccountToken == nil || transaction.appAccountToken == member
                    || MembershipMath.isGuest(transaction.appAccountToken),
                  let plan = AppStoreProducts.plan(for: transaction.productID) else { continue }
            let trouble: PlanRenewal.Trouble?
            switch status.state {
            case .inGracePeriod: trouble = .grace(until: info.gracePeriodExpirationDate)
            case .inBillingRetryPeriod: trouble = .retry
            default: trouble = nil
            }
            guard status.state == .subscribed || trouble != nil else { continue }
            return PlanRenewal(plan: plan, renews: info.willAutoRenew,
                               next: info.autoRenewPreference.flatMap(AppStoreProducts.plan),
                               trouble: trouble, transaction: transaction.id)
        }
        return nil
    }

    /// The local test file has another group than the App Store, so it is read, not written here.
    /// The last purchase knows it too, when the prices are not loaded.
    private func group() async -> String? {
        if let known = products.values.compactMap({ $0.subscription?.subscriptionGroupID }).first { return known }
        for id in AppStoreProducts.ids.values {
            if case .verified(let last)? = await StoreKit.Transaction.latest(for: id), let group = last.subscriptionGroupID { return group }
        }
        return nil
    }

    // MARK: Buying

    func buy(_ plan: MembershipPlan, for member: UUID) async throws -> PurchaseOutcome {
        guard allowsPurchases else { throw ShopProblem.notAllowed }
        if products[plan] == nil { _ = try await offers(for: [plan]) }
        guard let product = products[plan] else { throw ShopProblem.region }
        let options: Set<Product.PurchaseOption> = [.appAccountToken(member)]
        let result: Product.PurchaseResult
        do {
            if let scene = Self.scene {
                result = try await product.purchase(confirmIn: scene, options: options)
            } else {
                result = try await product.purchase(options: options)
            }
        } catch {
            throw Self.problem(error)
        }
        switch result {
        case .success(let signed): return Self.purchase(signed).map(PurchaseOutcome.paid) ?? .unverified
        case .pending: return .pending
        case .userCancelled: return .cancelled
        @unknown default: throw ShopProblem.failed
        }
    }

    func sync() async throws {
        do { try await AppStore.sync() } catch { throw Self.problem(error) }
    }

    func manage() async throws {
        guard let scene = Self.scene else { throw ShopProblem.failed }
        try await AppStore.showManageSubscriptions(in: scene)
    }

    func refund(_ transaction: UInt64) async throws {
        guard let scene = Self.scene else { throw ShopProblem.failed }
        _ = try await StoreKit.Transaction.beginRefundRequest(for: transaction, in: scene)
    }

    static var scene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    static func problem(_ error: any Error) -> ShopProblem {
        switch error {
        case let known as ShopProblem: known
        case StoreKitError.userCancelled: .cancelled
        case StoreKitError.networkError: .offline
        case StoreKitError.notAvailableInStorefront, Product.PurchaseError.productUnavailable: .region
        case Product.PurchaseError.purchaseNotAllowed: .notAllowed
        default: .failed
        }
    }
}
