import Foundation
import Observation

/// The plan of this login: what it opens, and buying or restoring it.
///
/// Access of a member follows the server alone. A purchase shows as "finishing activation" until the
/// server has confirmed it, and nothing is for sale while one waits. Somebody without an account can
/// subscribe too, see MembershipStore+Guest.swift. Then the App Store alone decides.
@MainActor @Observable
final class MembershipStore {
    enum Activity: Equatable { case idle, buying, restoring, checking }

    /// What stands in the way, shown as a card on the plans.
    enum Notice: Equatable {
        /// This Apple Account pays for another member now, or did before.
        case otherAccount, otherAccountBefore
        case testPurchase, rejected
        case webPayment
        case webPlan(until: Date?)
        case billingDown
    }

    // The files next to this one change these. Screens only read them.
    var status: LoadState<MembershipStatus> = .idle
    var offers: LoadState<PlanPrices> = .idle
    var renewal: PlanRenewal?
    var country: String?
    var activity: Activity = .idle
    var notice: Notice?
    /// The plan that waits for approval.
    var approval: MembershipPlan?
    /// Since when a paid transaction waits for the server.
    var verifyingSince: Date?
    /// Set once after a first activation. Whoever greets the member clears it.
    var welcome: Membership?
    /// Nil for a guest.
    private(set) var account: String?
    /// What a guest pays for on this device, until it has an account.
    var guestPlan: AppleReceipt?
    /// What the sign-in says about the plan, until the first answer.
    private var signedInWithPlus = false

    var tier: Membership? { isGuest ? guestPlan?.plan.tier : status.value?.tier }
    var hasPlus: Bool { isGuest ? guestPlan != nil : status.value?.plusActive ?? signedInWithPlus }
    var isCreator: Bool { tier == .creator }
    var isGuest: Bool { account == nil }

    /// What the server sells through the App Store. It is asked again before every purchase.
    var sellablePlans: Set<MembershipPlan> {
        // A guest has no status: they see what the App Store has. After signing in the server decides.
        isGuest ? Set(AppStoreProducts.ids.keys) : status.value?.sellablePlans ?? []
    }

    var sellsCreator: Bool { sellablePlans.contains { $0.tier == .creator } }
    /// Only a plan that Apple bills can move up. Apple settles the difference.
    var canUpgrade: Bool { tier == .plus && (isGuest || status.value?.provider == "apple") && sellsCreator }
    var paymentIssue: PaymentIssue? { status.value?.paymentIssue(renewal: renewal) }
    var closingWarning: ClosingWarning? { status.value?.closingWarning(renewal: renewal) }

    @ObservationIgnored let api: OnvoAPI
    @ObservationIgnored let shop: any PlanShop
    @ObservationIgnored let now: () -> Date
    @ObservationIgnored let sleep: @Sendable (TimeInterval) async throws -> Void
    @ObservationIgnored let defaults: UserDefaults
    /// Opens the account of a guest's purchase and signs in there. Set by the app.
    @ObservationIgnored var openAccount: (@MainActor (PlanPurchase) async -> OpenedAccount)?
    @ObservationIgnored private var onChange: (@MainActor () async -> Void)?
    @ObservationIgnored private var loadedAt: Date?
    @ObservationIgnored private var offersTurn = 0
    @ObservationIgnored private var listening: Task<Void, Never>?

    // The work on transactions, in MembershipStore+Transactions.swift.
    @ObservationIgnored var sending: Set<UInt64> = []
    @ObservationIgnored var retries: [UInt64: Task<Void, Never>] = [:]
    /// Refused in this session. Only the member's own wish sends them again.
    @ObservationIgnored var refused: Set<UInt64> = []
    @ObservationIgnored var finished: Set<UInt64> = []
    @ObservationIgnored var waitingFor: Membership?
    /// False while old transactions are cleaned up after the start, which is no reason to celebrate.
    @ObservationIgnored var hasSettled = false

    init(api: OnvoAPI, shop: (any PlanShop)? = nil, defaults: UserDefaults = .standard,
         now: @escaping () -> Date = Date.init,
         sleep: @escaping @Sendable (TimeInterval) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }) {
        self.api = api
        self.shop = shop ?? PlanShops.standard()
        self.defaults = defaults
        self.now = now
        self.sleep = sleep
    }

    deinit { listening?.cancel() }

    /// The buyer as Apple carries it. Nil for a guest.
    var member: UUID? { MembershipMath.accountToken(userID: account) }
    var memory: MembershipMemory? { account.map { MembershipMemory(member: $0, defaults: defaults) } }

    // MARK: Lifetime

    /// Call it after the sign-in, when the app comes to the front and when the plans open. The
    /// first call for a member starts listening to the App Store.
    /// - Parameter onChange: runs whenever the plan turned into another one, also in the background.
    func start(account: String?, hasPlus: Bool, onChange: @escaping @MainActor () async -> Void) async {
        guard let account else { return }
        self.onChange = onChange
        signedInWithPlus = hasPlus
        if self.account != account {
            self.account = account
            approval = memory?.approval(at: now())
            listen()
            if status.value == nil, let known: MembershipStatus = await api.client.cached(Self.request),
               status.value == nil, self.account == account {
                status = .loaded(known)
            }
        }
        if loadedAt.map({ now().timeIntervalSince($0) >= 60 }) ?? true { await refresh() }
        await reconcile()
        await refreshRenewal()
        hasSettled = true
    }

    /// The end of the login. An unfinished transaction stays with StoreKit for the next one.
    func signedOut() {
        listening?.cancel()
        listening = nil
        retries.values.forEach { $0.cancel() }
        retries = [:]
        account = nil
        guestPlan = nil
        signedInWithPlus = false
        loadedAt = nil
        onChange = nil
        status = .idle
        renewal = nil
        notice = nil
        approval = nil
        verifyingSince = nil
        welcome = nil
    }

    /// What happens in the App Store while the app runs. Starting again changes nothing for a guest.
    func listenAsGuest() {
        if listening == nil { listen() }
    }

    private func listen() {
        listening?.cancel()
        listening = Task { [weak self, shop] in
            for await purchase in shop.updates() {
                guard let self, !Task.isCancelled else { return }
                if self.isGuest { await self.startAsGuest() } else { await self.arrived(purchase) }
            }
        }
    }

    // MARK: Status

    private static let request = Endpoint.get("subscriptions/me", cache: true)

    /// Also after a request that needs a plan was refused.
    func refresh() async {
        guard !isGuest else { return }
        status.begin()
        do {
            try await take(renewsCopy: false) { try await self.api.client.request(Self.request) }
        } catch {
            guard !isGuest else { return }
            status.finish(.failure(error))
        }
    }

    /// Straight from the server, never the saved copy.
    func confirm() async throws -> MembershipStatus {
        try await take { try await self.api.subscriptions.status() }
    }

    /// Takes an answer over, unless somebody else has signed in by now.
    @discardableResult
    func take(renewsCopy: Bool = true, _ answer: () async throws -> MembershipStatus) async throws -> MembershipStatus {
        let asker = account
        let next = try await answer()
        guard asker == account, asker != nil else { throw CancellationError() }
        let isOther = apply(next)
        // The copy for the next start is written only by the request in `refresh`.
        if isOther, renewsCopy { Task { let _: MembershipStatus? = try? await api.client.request(Self.request) } }
        return next
    }

    /// True when the plan is another one now.
    private func apply(_ next: MembershipStatus) -> Bool {
        let isOther = status.value.map { $0.tier != next.tier } ?? (signedInWithPlus != next.plusActive)
        status = .loaded(next)
        loadedAt = now()
        if let tier = next.tier {
            if approval.map({ $0.tier == tier }) == true { setApproval(nil) }
            // Apple may tell the server before this phone gets through.
            if verifyingSince != nil, waitingFor == nil || waitingFor == tier { verifyingSince = nil }
        }
        signedInWithPlus = next.plusActive
        if isOther, let onChange { Task { await onChange() } }
        return isOther
    }

    func setApproval(_ plan: MembershipPlan?) {
        guard approval != plan else { return }
        approval = plan
        memory?.setApproval(plan, at: now())
    }

    // MARK: App Store

    func loadOffers() async {
        // The plans for sale and the country can change while Apple still answers.
        offersTurn += 1
        let turn = offersTurn
        let country = await shop.country()
        guard turn == offersTurn else { return }
        self.country = country
        let plans = sellablePlans
        guard !plans.isEmpty else { return offers = .loaded(PlanPrices([])) }
        // A failure can be tried again, an empty shelf too: the country may have changed.
        if offers.value?.offers.isEmpty != false { offers = .loading }
        do {
            let found = try await shop.offers(for: plans).filter { plans.contains($0.plan) }
            if turn == offersTurn { offers.finish(.success(PlanPrices(found))) }
        } catch {
            if turn == offersTurn { offers.finish(.failure(error)) }
        }
    }

    func refreshRenewal() async {
        guard member != nil || guestPlan != nil else { return }
        let asker = member
        let next = await shop.renewal(of: asker)
        if member == asker { renewal = next }
    }

    /// Keeps prices and the renewal line right while the plans are on screen.
    func watchShop() async {
        for await _ in shop.changes() {
            await loadOffers()
            if isGuest { await startAsGuest() } else { await refreshRenewal() }
        }
    }
}
