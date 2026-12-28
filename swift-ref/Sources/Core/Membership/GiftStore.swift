import Foundation
import Observation

/// ONVO Plus as a present: what came for this member, and what they give to others.
@MainActor @Observable
final class GiftStore {
    enum Answer: Equatable {
        /// The friend has it.
        case sent
        /// Paid, or asked for. The rest happens without this screen.
        case waiting
        case cancelled
        /// They have Plus already, or nothing can be given to them. Nobody paid.
        case impossible
        case failed(ShopProblem)
    }

    /// Nobody has looked at these yet. The oldest comes first.
    private(set) var arrived: [ReceivedGift] = []
    /// What there is to give, the shortest first. Empty where gifts are not sold, and then nothing offers them.
    private(set) var prices: [GiftPrice] = []

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let shop: any GiftShop
    @ObservationIgnored private let sleep: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored private var isMember = false
    @ObservationIgnored private var listening: Task<Void, Never>?
    /// One request for each wish, so that trying again never makes a second order.
    @ObservationIgnored private var requests: [Wish: UUID] = [:]
    /// The server does not know these as gifts of this member. The next start of the app asks again.
    @ObservationIgnored private var refused: Set<UInt64> = []
    @ObservationIgnored private var looked: Set<String> = []

    private struct Wish: Hashable {
        let months: Int
        let recipient: String
    }

    init(api: OnvoAPI, shop: any GiftShop,
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.api = api
        self.shop = shop
        self.sleep = sleep
    }

    var allowsPurchases: Bool { shop.allowsPurchases }

    /// With every start and return of the app.
    /// - Parameter lengths: the months the server takes purchases for.
    func start(lengths: [Int]) async {
        isMember = true
        if listening == nil {
            listening = Task { [weak self, shop] in
                for await purchase in shop.updates() { await self?.deliver(purchase) }
            }
        }
        await check()
        if prices.isEmpty, !lengths.isEmpty, let found = try? await shop.prices(for: lengths), isMember { prices = found }
        for purchase in await shop.open() { await deliver(purchase) }
    }

    func signedOut() {
        isMember = false
        listening?.cancel()
        listening = nil
        arrived = []
        requests = [:]
        refused = []
        looked = []
    }

    // MARK: Received

    /// Looks for gifts that came. Also after every change of the notifications.
    func check() async {
        guard isMember, let gifts = try? await api.gifts.pending(), isMember else { return }
        let news = gifts.filter { !$0.seen && !looked.contains($0.order) }
        if news != arrived { arrived = news }
    }

    /// For a gift that is opened again from its notification.
    func gift(_ order: String) async throws -> ReceivedGift {
        if let known = arrived.first(where: { $0.order == order }) { return known }
        return try await api.gifts.gift(order)
    }

    func didLook(at order: String) {
        guard looked.insert(order).inserted else { return }
        arrived.removeAll { $0.order == order }
        Task { [api] in try? await api.gifts.seen(order) }
    }

    // MARK: Giving

    /// Nil while nobody could tell.
    func canGive(to account: String) async -> Bool? {
        do {
            return try await api.gifts.offer(for: account).available
        } catch {
            return (error as? APIError).map { [400, 404].contains($0.httpStatus) } == true ? false : nil
        }
    }

    /// Makes the order, lets the App Store ask for the money, and hands the payment over.
    func give(_ months: Int, to account: String) async -> Answer {
        let wish = Wish(months: months, recipient: account)
        let order: UUID
        do {
            order = try await reserve(wish)
        } catch let error as APIError {
            return switch error.httpStatus {
            case 0: .failed(.offline)
            case 400, 404, 409: .impossible
            case 503: .failed(.unavailable)
            default: .failed(.failed)
            }
        } catch {
            return .failed(.failed)
        }
        do {
            switch try await shop.buy(months, order: order) {
            case .paid(let purchase):
                requests[wish] = nil
                return await deliver(purchase) ? .sent : .waiting
            case .pending:
                requests[wish] = nil
                return .waiting
            case .cancelled: return .cancelled
            case .unverified: return .failed(.failed)
            }
        } catch {
            let problem = error as? ShopProblem ?? .failed
            return problem == .cancelled ? .cancelled : .failed(problem)
        }
    }

    private func reserve(_ wish: Wish) async throws -> UUID {
        let known = requests[wish]
        let request = known ?? UUID()
        requests[wish] = request
        do {
            return try await api.gifts.reserve(wish.months, for: wish.recipient, request: request)
        } catch let error as APIError where error.httpStatus == 409 {
            requests[wish] = nil
            // An order that nobody pays for ends after a while. The wish is still the same.
            guard known != nil else { throw error }
            return try await reserve(wish)
        }
    }

    /// - Returns: whether the gift has arrived. Until then the App Store keeps the purchase, and Apple tells
    ///   the server about it too.
    @discardableResult
    private func deliver(_ purchase: GiftPurchase) async -> Bool {
        for pause in [0, 2, 5] {
            if pause > 0 { try? await sleep(TimeInterval(pause)) }
            guard isMember, !refused.contains(purchase.id) else { return false }
            do {
                let order = try await api.gifts.deliver(purchase.order, signedTransaction: purchase.signed)
                await purchase.finish()
                return order.isDelivered
            } catch {
                guard let error = error as? APIError, [400, 403, 404].contains(error.httpStatus) else { continue }
                refused.insert(purchase.id)
            }
        }
        return false
    }
}
