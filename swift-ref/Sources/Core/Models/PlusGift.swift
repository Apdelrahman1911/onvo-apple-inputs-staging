import Foundation

/// ONVO Plus that somebody gave to this member.
struct ReceivedGift: Decodable, Identifiable, Equatable, Sendable {
    let order: String
    let months: Int
    let sender: Author?
    let endsAt: Date?
    let seen: Bool

    var id: String { order }
    func isOver(at now: Date) -> Bool { endsAt.map { $0 <= now } ?? false }

    private enum CodingKeys: String, CodingKey { case order, months, sender, endsAt, seen }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        order = try c.decode(String.self, forKey: .order)
        months = try c.decode(Int.self, forKey: .months)
        sender = c.read(.sender)
        endsAt = c.readDate(.endsAt)
        seen = c.read(.seen, or: false)
    }
}

/// How a gift stands, for whoever paid for it.
struct GiftOrder: Decodable, Sendable {
    let order: String
    let state: String

    /// The friend has it.
    var isDelivered: Bool { state == "active" }
}

/// Whether somebody can be given Plus at the moment.
struct GiftOffer: Decodable, Sendable {
    let available: Bool
}

enum GiftLength {
    /// "3 months", in the language of the app and with its own rules for numbers.
    static func text(_ months: Int, locale: Locale) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.allowedUnits = .month
        formatter.unitsStyle = .full
        return formatter.string(from: DateComponents(month: months)) ?? "\(months)"
    }
}
