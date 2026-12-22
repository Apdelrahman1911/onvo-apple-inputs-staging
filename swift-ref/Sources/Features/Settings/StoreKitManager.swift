import Foundation
import StoreKit
import UIKit
import Observation

/// Native Apple In-App Purchase for onvo Plus (StoreKit 2). Loads the
/// subscription products, runs the purchase flow, listens for renewals/refunds,
/// and exposes the current entitlement. After a verified purchase it hands the
/// signed transaction to the backend (`subscriptions/apple`) for server-side
/// validation + instant Plus; the App Store Server Notifications webhook is the
/// ongoing source of truth for the backend `plus_active`.
@MainActor @Observable
final class StoreKitManager {
    /// Product ids configured in App Store Connect (and Onvo.storekit for local
    /// testing). Match the products in subscription group 21708846 ("onvo Plus").
    /// Keep in sync with apps/api/src/modules/subscriptions/apple.client.ts →
    /// planForProductId.
    static let monthlyID = "me.onvo.ONVO.Monthly"
    static let annualID = "me.onvo.ONVO.Annual"
    static let productIDs = [monthlyID, annualID]

    private(set) var products: [Product] = []
    private(set) var entitled = false
    private(set) var loadFailed = false
    /// Apple environment of the current entitlement (`.xcode` for a local
    /// `Onvo.storekit` test purchase, `.sandbox` for Sandbox/TestFlight,
    /// `.production` for the live App Store). `nil` when not entitled. Lets the
    /// paywall explain a stuck local-test purchase the prod API can't verify.
    private(set) var entitlementEnvironment: AppStore.Environment?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = listenForTransactions()
    }

    deinit {
        updatesTask?.cancel()
    }

    func product(for plan: SubscriptionsAPI.Plan) -> Product? {
        products.first { $0.id == (plan == .monthly ? Self.monthlyID : Self.annualID) }
    }

    /// Encode the onvo user id into a UUID that Apple carries on the transaction
    /// as `appAccountToken`, so our App Store Server Notifications webhook can map
    /// a renewal/cancel back to the buyer even before the client link call lands.
    /// Format: `00000000-0000-0000-0000-<uid as 12 hex digits>`.
    static func accountToken(forUserID id: String?) -> UUID? {
        guard let id, let n = UInt64(id) else { return nil }
        return UUID(uuidString: "00000000-0000-0000-0000-" + String(format: "%012llx", n))
    }

    func loadProducts() async {
        do {
            products = try await Product.products(for: Self.productIDs)
                .sorted { $0.price < $1.price }
            loadFailed = products.isEmpty
        } catch {
            loadFailed = true
        }
        await refreshEntitlement()
    }

    enum PurchaseResult { case success(Transaction), pending, cancelled, failed }

    func purchase(_ product: Product, appAccountToken: UUID) async -> PurchaseResult {
        do {
            switch try await product.purchase(options: [.appAccountToken(appAccountToken)]) {
            case .success(let verification):
                guard case .verified(let transaction) = verification else { return .failed }
                entitled = true
                entitlementEnvironment = transaction.environment
                await notifyBackend(verification)
                return .success(transaction)
            case .pending: return .pending
            case .userCancelled: return .cancelled
            @unknown default: return .failed
            }
        } catch {
            return .failed
        }
    }

    /// Restore an existing subscription after a reinstall or a new login: sync
    /// with the App Store, refresh the local entitlement, and re-hand the signed
    /// transaction to the backend so it links to the *currently* logged-in user.
    /// Returns true if an active entitlement was found and re-linked.
    func restore() async -> Bool {
        try? await AppStore.sync()
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Self.productIDs.contains(t.productID), t.revocationDate == nil {
                entitled = true
                entitlementEnvironment = t.environment
                return await notifyBackend(result)
            }
        }
        entitled = false
        entitlementEnvironment = nil
        return false
    }

    /// Open the system "Manage Subscriptions" sheet (Apple-managed billing).
    func showManageSubscriptions() async {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
        try? await AppStore.showManageSubscriptions(in: scene)
    }

    func refreshEntitlement() async {
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result, Self.productIDs.contains(t.productID), t.revocationDate == nil {
                entitled = true
                entitlementEnvironment = t.environment
                return
            }
        }
        entitled = false
        entitlementEnvironment = nil
    }

    private func listenForTransactions() -> Task<Void, Never> {
        Task { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result,
                      Self.productIDs.contains(transaction.productID) else { continue }
                await self?.notifyBackend(result)
                await self?.refreshEntitlement()
            }
        }
    }

    /// Hand the signed transaction to the backend, which verifies it against
    /// Apple's certs, grants Plus, and records the originalTransactionId → user
    /// link for the notifications webhook. Returns whether the backend accepted it
    /// — the caller must NOT swallow this, so a failed link can be retried (the
    /// purchase/restore flow and the app-level reconcile both re-send on failure).
    @discardableResult
    func notifyBackend(_ verification: VerificationResult<Transaction>) async -> Bool {
        do {
            guard let api = APIClientHolder.shared, case .verified(let transaction) = verification else { return false }
            try await api.subscriptions.apple(signedTransaction: verification.jwsRepresentation)
            await transaction.finish()
            return true
        } catch {
            return false
        }
    }
}

/// Lightweight bridge so StoreKitManager can reach the API without a hard
/// dependency on AppModel (set once at launch).
enum APIClientHolder {
    @MainActor static var shared: OnvoAPI?
}
