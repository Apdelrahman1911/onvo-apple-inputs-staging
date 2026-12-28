import Foundation

/// What ONVO Plus tells about the sender of an anonymous question. Everybody else sees it locked.
enum SenderHint: Codable, Sendable, Equatable {
    case locked
    case revealed(id: String?, country: String?, device: String?)

    enum CodingKeys: String, CodingKey { case state, id, country, device }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let state: String? = c.read(.state)
        if state == "revealed" {
            self = .revealed(id: c.readID(.id), country: c.read(.country), device: c.read(.device))
        } else {
            self = .locked
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .locked:
            try c.encode("locked", forKey: .state)
        case let .revealed(id, country, device):
            try c.encode("revealed", forKey: .state)
            try c.encodeIfPresent(id, forKey: .id)
            try c.encodeIfPresent(country, forKey: .country)
            try c.encodeIfPresent(device, forKey: .device)
        }
    }

    var isLocked: Bool { if case .locked = self { return true }; return false }
}

/// What happened to a question the viewer sent.
struct SentStatus: Codable, Sendable, Equatable {
    let answered: Bool
    /// Only ONVO Plus sees whether the question was read.
    let receipt: SentReceipt
}

extension SentStatus {
    private enum CodingKeys: String, CodingKey { case answered, receipt }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        answered = c.read(.answered, or: false)
        receipt = c.read(.receipt, or: .locked)
    }
}

enum SentReceipt: Codable, Sendable, Equatable {
    case locked
    case revealed(status: DeliveryStatus)

    enum DeliveryStatus: String, Codable, Sendable { case sent, delivered, seen }
    enum CodingKeys: String, CodingKey { case state, status }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let state: String? = c.read(.state)
        if state == "revealed" {
            // A state this build does not know is at least "sent".
            self = .revealed(status: c.read(.status, or: .sent))
        } else {
            self = .locked
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .locked: try c.encode("locked", forKey: .state)
        case let .revealed(status):
            try c.encode("revealed", forKey: .state)
            try c.encode(status, forKey: .status)
        }
    }
}

/// `GET messages/:id/sender-location`, with ONVO Plus.
struct SenderLocation: Decodable, Sendable, Equatable {
    let country: String?
    let city: String?
    let lat: Double?
    let lng: Double?
    /// False when the point is only the middle of the country.
    let precise: Bool

    private enum CodingKeys: String, CodingKey { case country, city, lat, lng, precise }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        country = c.readText(.country)
        city = c.readText(.city)
        lat = c.read(.lat)
        lng = c.read(.lng)
        precise = c.read(.precise, or: false)
    }
}
