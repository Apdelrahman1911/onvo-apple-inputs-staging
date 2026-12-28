import Foundation
import OnvoPlay
import UIKit

/// Words about rooms that need more than a key.
@MainActor
enum RoomWords {
    /// "5/8", in this order in both writing directions.
    static func seats(_ room: Room) -> String { "\u{2066}\(room.occupied)/\(room.capacity)\u{2069}" }

    /// The name in its own direction: its first strong letter decides, not the language of the app.
    static func name(_ room: Room) -> String { "\u{2068}\(room.name)\u{2069}" }

    /// The quiet line below the name: the game, and the free seats or what stands in the way.
    static func standing(_ room: Room, of game: Game?) -> String {
        [game.map(PlayerText.title), RoomMark(room).map { tr($0.titleKey) } ?? tr("rooms.seatsFree", count: room.freeSeats)]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func countries(_ codes: [String]) -> String {
        let names = codes.map { code in PlayerText.country(code).map(PlayerText.countryName) ?? code }
        return names.formatted(.list(type: .and).locale(Locale(identifier: L.shared.locale.rawValue)))
    }

    static func button(_ action: RoomAction, isShort: Bool = false) -> String { tr(action.titleKey(isShort: isShort)) }

    /// Everything a card shows, for VoiceOver.
    static func card(_ item: RoomItem, isInside: Bool) -> String {
        let room = item.room
        let state = isInside ? "rooms.state.yours" : RoomMark(room)?.titleKey ?? "rooms.state.open"
        var parts = [tr("rooms.a11y.card", ["room": room.name, "game": PlayerText.title(of: item.game), "state": tr(state),
                                            "occupied": room.occupied, "capacity": room.capacity])]
        if let host = item.people?.first(where: \.isHost) {
            parts.append(tr("rooms.a11y.hostedBy", ["name": host.name]))
        }
        if let host = PlayerText.country(room.creatorCountry) {
            parts.append(tr("rooms.a11y.host", ["country": PlayerText.countryName(host)]))
        }
        if !room.allowedCountries.isEmpty {
            parts.append(tr("rooms.a11y.countries", ["countries": countries(room.allowedCountries)]))
        }
        return parts.joined(separator: ". ")
    }

    /// The time a room may last, such as "2 hours".
    static func lifetime(_ seconds: Double) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .wide)
            .locale(L.shared.locale.format()))
    }

    /// The address of a room. It never carries the code.
    static func link(game: String, room: String) -> URL {
        OnvoConfig.webBaseURL.appendingPathComponent("games/\(game)/rooms/\(room)")
    }

    static func copyLink(game: String, room: String) {
        UIPasteboard.general.string = link(game: game, room: room).absoluteString
        ToastCenter.shared.success(tr("share.copied"))
    }
}

extension RoomMark {
    var icon: OnvoIcon {
        switch self {
        case .locked: .lock
        case .full: .people
        case .approval: .hand
        case .code: .key
        }
    }
}
