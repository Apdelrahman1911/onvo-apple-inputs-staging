import Foundation

/// The paid plan of an account.
enum Membership: String, Codable, Sendable, Hashable { case plus, creator }

/// A paid plan id as the server stores it. An id this build does not know stays
/// readable, so a new plan never breaks an installed app.
struct MembershipPlan: RawRepresentable, Hashable, Codable, Sendable {
    enum Period: String, CaseIterable, Sendable { case monthly, annual }

    let rawValue: String

    static let plusMonthly = MembershipPlan(rawValue: "plus_monthly")
    static let plusAnnual = MembershipPlan(rawValue: "plus_annual")
    static let creatorMonthly = MembershipPlan(rawValue: "creator_monthly")
    static let creatorAnnual = MembershipPlan(rawValue: "creator_annual")

    /// Only the two Creator ids mean Creator. Everything else counts as Plus, as on the web.
    var tier: Membership { self == .creatorMonthly || self == .creatorAnnual ? .creator : .plus }

    var period: Period? {
        if rawValue.hasSuffix("_annual") { return .annual }
        if rawValue.hasSuffix("_monthly") { return .monthly }
        return nil
    }
}

/// `GET subscriptions/me`. `POST subscriptions/apple` and `subscriptions/sync` answer with the
/// same object.
struct MembershipStatus: Decodable, Equatable, Sendable {
    let plusActive: Bool
    let appleAvailable: Bool
    let webAvailable: Bool
    /// Plans the server grants for App Store purchases. Servers without the field honour the two Plus plans.
    let applePlans: [MembershipPlan]?
    /// The gifts it takes App Store purchases for, in months. Nil on servers without them.
    let appleGifts: [Int]?
    /// True once the server lets a lapsed App Store subscription be bought again from another ONVO account.
    let appleRelink: Bool
    /// Prices on the web in cents. Never show them beside an App Store price.
    let webOffers: WebOffers?
    let plan: MembershipPlan?
    let state: String?
    let provider: String?
    let currentPeriodEnd: Date?
    let checkout: WebCheckout?
    /// How many stories may run at once, and for how many days each. Nil on servers with one story a day.
    let storyLimit: Int?
    let storyMaxDays: Int?

    private enum CodingKeys: String, CodingKey {
        case storyLimit, storyMaxDays
        case plusActive, appleAvailable, webAvailable, applePlans, appleGifts, appleRelink, webOffers, plan, state
        case provider, currentPeriodEnd, checkout
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // Required on purpose: a malformed answer must never turn a paying member into a Free one.
        plusActive = try c.decode(Bool.self, forKey: .plusActive)
        appleAvailable = c.read(.appleAvailable, or: false)
        webAvailable = c.read(.webAvailable, or: false)
        applePlans = c.read(.applePlans)
        appleGifts = c.read(.appleGifts)
        appleRelink = c.read(.appleRelink, or: false)
        webOffers = c.read(.webOffers)
        plan = c.read(.plan)
        state = c.readText(.state)
        provider = c.readText(.provider)
        currentPeriodEnd = c.readDate(.currentPeriodEnd)
        checkout = c.read(.checkout)
        storyLimit = c.read(.storyLimit)
        storyMaxDays = c.read(.storyMaxDays)
    }

    /// `plan` and `state` can stay filled after access lapses, so the tier always starts from `plusActive`.
    var tier: Membership? { plusActive ? (plan?.tier ?? .plus) : nil }

    var sellablePlans: Set<MembershipPlan> {
        appleAvailable ? Set(applePlans ?? [.plusMonthly, .plusAnnual]) : []
    }
}

struct WebOffers: Decodable, Equatable, Sendable {
    let plusMonthly: Int?
    let plusAnnual: Int?
}

/// The latest order on the web, if there is one.
struct WebCheckout: Decodable, Equatable, Sendable {
    /// opening, open, pending, active, grace, due or ended.
    let state: String
    let plan: MembershipPlan?
    let confirmed: Bool
    let welcome: Bool
    /// Present only while `state` is `open`.
    let order: String?

    private enum CodingKeys: String, CodingKey { case state, plan, confirmed, welcome, order }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // An order must never disappear because of one odd field: it can stop a second payment.
        state = c.readText(.state) ?? "unknown"
        plan = c.read(.plan)
        confirmed = c.read(.confirmed, or: false)
        welcome = c.read(.welcome, or: false)
        order = c.readText(.order)
    }

    /// Money may already be on its way for this order, and buying again could charge twice.
    /// A state this build does not know counts as that too. `open` is handled on its own.
    var blocksPurchase: Bool { !["open", "active", "ended"].contains(state) }
    var needsPayment: Bool { state == "due" || state == "grace" }
}

enum MembershipMath {
    /// The member id as Apple carries it. The server accepts only this exact shape.
    static func accountToken(userID: String?) -> UUID? {
        guard let userID, let id = UInt64(userID), id > 0, id <= 0xffff_ffff_ffff else { return nil }
        return UUID(uuidString: "00000000-0000-0000-0000-" + String(format: "%012llx", id))
    }

    /// Who buys without an account. It names nobody: "onvo", "gu" and random digits. The server knows the shape and
    /// gives such a purchase to the first account that brings it.
    static func guestToken() -> UUID {
        UUID(uuidString: guestMark + UUID().uuidString.dropFirst(guestMark.count))!
    }

    static func isGuest(_ buyer: UUID?) -> Bool { buyer?.uuidString.hasPrefix(guestMark) == true }

    private static let guestMark = "6F6E766F-6775-4573-"

    /// What a year saves against twelve months. Nil when there is nothing to show.
    static func yearlySavings(monthly: Decimal, annual: Decimal) -> (amount: Decimal, percent: Int)? {
        let year = monthly * 12
        guard year > 0, annual < year else { return nil }
        let share = NSDecimalNumber(decimal: (year - annual) / year * 100).doubleValue
        let percent = Int(share.rounded())
        return percent > 0 ? (year - annual, percent) : nil
    }
}
