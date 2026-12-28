#if DEBUG
import SwiftUI
import OnvoPlay

/// Rooms and games for previews only.
enum RoomSamples {
    static let game = make("mosslight", "Mosslight", minimum: 1, capacity: 8)
    static let games = [game, make("glass-racers", "Glass Racers", minimum: 2, capacity: 12),
                        make("tide-and-tower", "Tide and Tower", minimum: 2, capacity: 4)].compactMap { $0 }

    static var items: [RoomItem] {
        let rooms = [
            room("a1", "Friday laps", occupied: 5, capacity: 8, country: "DE"),
            room("b2", "بناة الهدوء", occupied: 2, capacity: 12, approval: true, country: "JO", allowed: ["JO", "SA", "EG", "AE"]),
            room("c3", "Two on a wire", occupied: 4, capacity: 4),
            room("d4", "Doors closed", occupied: 3, capacity: 8, locked: true),
        ]
        return rooms.enumerated().compactMap { index, room in
            games.isEmpty ? nil : RoomItem(game: games[index % games.count], room: room)
        }
    }

    private static func room(_ id: String, _ name: String, occupied: Int, capacity: Int, approval: Bool = false,
                             locked: Bool = false, country: String? = nil, allowed: [String] = []) -> Room {
        Room(RoomListing(id: String(repeating: id, count: 10), name: name, capacity: capacity, occupied: occupied, playing: occupied,
                         requiresApproval: approval, locked: locked, allowGuests: true, creatorCountry: country,
                         allowedCountries: allowed))
    }

    private static func make(_ id: String, _ title: String, minimum: Int, capacity: Int) -> Game? {
        let json = """
        {"game":"\(id)","version":3,"sha256":"\(String(repeating: "0", count: 64))","title":"\(title)",
         "description":"Build, race and get lost together. Every round changes the map.","category":"adventure",
         "online":true,"solo":true,"guests":true,"minPlayers":\(minimum),"min_players":\(minimum),"capacity":\(capacity),"images":[],
         "creator":"lina","creatorProfile":{"id":"7","displayName":"Lina"},"ratingCount":0,"replyCount":0,"publicRooms":2,"playersOnline":9}
        """
        return try? JSONDecoder().decode(Game.self, from: Data(json.utf8))
    }
}

extension View {
    @MainActor
    func roomPreviewSetting() -> some View {
        let model = AppModel()
        return environment(model).environment(model.router).environment(model.play).environment(model.toasts)
            .session(model.session)
            .background(OnvoColor.canvas)
    }
}
#endif
