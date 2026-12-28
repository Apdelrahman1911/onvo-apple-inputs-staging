import StoreKit
import UIKit

/// `GiftShop` on StoreKit 2.
@MainActor
final class AppStoreGiftShop: GiftShop {
    private var products: [Int: Product] = [:]

    var allowsPurchases: Bool { AppStore.canMakePayments }

    func prices(for lengths: [Int]) async throws -> [GiftPrice] {
        do {
            for product in try await Product.products(for: lengths.compactMap { AppStoreProducts.gifts[$0] }) {
                if let months = AppStoreProducts.giftMonths(for: product.id) { products[months] = product }
            }
        } catch {
            throw AppStoreShop.problem(error)
        }
        return lengths.sorted().compactMap { months in
            products[months].map { GiftPrice(months: months, price: $0.price, displayPrice: $0.displayPrice) }
        }
    }

    func buy(_ months: Int, order: UUID) async throws -> GiftOutcome {
        guard allowsPurchases else { throw ShopProblem.notAllowed }
        guard let product = products[months] else { throw ShopProblem.region }
        let options: Set<Product.PurchaseOption> = [.appAccountToken(order)]
        let result: Product.PurchaseResult
        do {
            if let scene = AppStoreShop.scene {
                result = try await product.purchase(confirmIn: scene, options: options)
            } else {
                result = try await product.purchase(options: options)
            }
        } catch {
            throw AppStoreShop.problem(error)
        }
        switch result {
        case .success(let signed): return Self.purchase(signed).map(GiftOutcome.paid) ?? .unverified
        case .pending: return .pending
        case .userCancelled: return .cancelled
        @unknown default: throw ShopProblem.failed
        }
    }

    func open() async -> [GiftPurchase] {
        var purchases: [GiftPurchase] = []
        for await result in StoreKit.Transaction.unfinished {
            if let purchase = Self.purchase(result) { purchases.append(purchase) }
        }
        return purchases
    }

    func updates() -> AsyncStream<GiftPurchase> {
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

    /// A refund changes nothing here. Apple tells the server, which takes the gift back.
    nonisolated private static func purchase(_ result: VerificationResult<StoreKit.Transaction>) -> GiftPurchase? {
        guard case .verified(let transaction) = result, AppStoreProducts.giftMonths(for: transaction.productID) != nil,
              transaction.revocationDate == nil, let order = transaction.appAccountToken else { return nil }
        return GiftPurchase(id: transaction.id, order: order, signed: result.jwsRepresentation) { await transaction.finish() }
    }
}
