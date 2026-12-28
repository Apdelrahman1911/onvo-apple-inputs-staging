import Foundation
import OnvoPlay

/// The form for a new room. Name, seats, code, guests and identity cannot be changed later.
struct RoomDraft: Equatable {
    enum Visibility: Hashable, CaseIterable { case listed, link, code }

    static let maxName = 48

    /// Who may be in the room and what the game allows.
    struct Limits: Equatable {
        let title: String
        let seats: ClosedRange<Int>
        let allowsGuests: Bool

        init(title: String, capacity: Int, minPlayers: Int, allowsGuests: Bool) {
            self.title = title
            let most = max(1, capacity)
            // The service refuses rooms that are too small to start the game.
            seats = min(most, max(2, minPlayers))...most
            self.allowsGuests = allowsGuests
        }
    }

    let limits: Limits
    var anonymous = false
    /// Only for a player who hides the account.
    var nickname: String?
    /// Open rooms make the game lively. Whoever wants to be among friends chooses the link.
    var visibility: Visibility = .listed
    var code = ""
    var approval = false
    var name = ""
    var seats: Int
    var countries: [String] = []
    var guests = true
    var chat = true
    var voice = true
    var direct = true

    init(limits: Limits) {
        self.limits = limits
        seats = limits.seats.upperBound
    }

    var isCodeValid: Bool { visibility != .code || RoomCode.isValid(trimmedCode) }

    /// Only a hidden player has a nickname, and it may stay empty.
    var isNicknameValid: Bool { !anonymous || Self.isNickname(nickname ?? "") }

    static func isNickname(_ text: String) -> Bool {
        text.allSatisfy(\.isWhitespace) || RoomNickname.cleaned(text) != nil
    }

    private var trimmedCode: String { code.trimmingCharacters(in: .whitespaces) }

    /// - Parameters:
    ///   - voiceIncluded: nil when the plan is unknown. The service decides then.
    ///   - suffix: tells rooms without a name of their own apart, four hex digits.
    func options(voiceIncluded: Bool?, suffix: String) -> RoomOptions {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return RoomOptions(
            anonymous: anonymous ? true : nil,
            guestName: anonymous ? nickname.flatMap(RoomNickname.cleaned) : nil,
            allowGuests: limits.allowsGuests ? guests : nil,
            allowedCountries: countries.isEmpty ? nil : countries,
            name: typed.isEmpty ? "\(limits.title.prefix(40)) · \(suffix)" : String(typed.prefix(Self.maxName)),
            capacity: seats,
            listed: visibility == .listed,
            requiresApproval: approval,
            code: visibility == .code ? trimmedCode : nil,
            chat: chat,
            voice: voiceIncluded == true ? voice : nil,
            channels: RoomChannels(direct: direct))
    }

    static func randomSuffix() -> String {
        String(format: "%04X", UInt16.random(in: .min ... .max))
    }
}

/// Changes to the channels of a room. The service always takes the whole set, so every
/// change starts from the newest room.
enum ChannelEdit: Equatable, Sendable {
    static let maxGroups = 16
    static let maxLabel = 32
    static let range: ClosedRange<Double> = 1...1_000_000

    case chat(RoomChannels.Chat)
    case voice(RoomChannels.Voice)
    case direct(Bool)
    case add(id: String, label: String)
    case remove(id: String)
    /// Nil turns the distance effect off.
    case range(Double?)

    func applied(to channels: RoomChannels) -> RoomChannels {
        var next = channels
        switch self {
        case .chat(let chat): next.chat = chat
        case .voice(let voice): next.voice = voice
        case .direct(let direct): next.direct = direct
        case .add(let id, let label):
            let label = String(label.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxLabel))
            guard !label.isEmpty, next.groups.count < Self.maxGroups else { return channels }
            next.groups.append(RoomGroup(id: id, label: label))
        case .remove(let id): next.groups.removeAll { $0.id == id }
        case .range(let range):
            next.range = range.map { min(Self.range.upperBound, max(Self.range.lowerBound, $0)) }
        }
        return next
    }

    /// Without a room-wide conversation there are no private ones, whatever was chosen before.
    static func allowsDirect(_ channels: RoomChannels) -> Bool { channels.direct && channels.chat != .group }

    /// The number pad types the digits of the phone's language. Nil when nothing was typed.
    static func range(typed text: String) -> Double? {
        Double(text.compactMap(\.wholeNumberValue).map(String.init).joined())
    }

    static func newGroupID() -> String {
        let alphabet = "abcdefghijklmnopqrstuvwxyz0123456789"
        return "g" + String((0..<12).map { _ in alphabet.randomElement()! })
    }
}
