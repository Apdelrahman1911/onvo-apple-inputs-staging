#if DEBUG
import OnvoPlay
import SwiftUI

/// Every state of a shared game, an invitation and a room, with games of the demo.
///
///     -demo.gallery GameShareCard -demo.part posts|rooms|ended|chats
struct InviteGallery: View {
    enum Part: String, CaseIterable { case posts, rooms, ended, chats }

    @Environment(AppModel.self) private var app
    @State private var part = UserDefaults.standard.string(forKey: "demo.part").flatMap(Part.init) ?? .posts
    @State private var games: [Game] = []

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                Section {
                    VStack(spacing: 0) { if games.count > 3 { content } }.padding(.vertical, OnvoSpacing.lg)
                } header: {
                    ChipBar(selection: $part, choices: Part.allCases.map { Choice($0, $0.rawValue) }).pinnedHeader()
                }
            }
        }
        .background(OnvoColor.canvas)
        .task { games = await (try? app.api.games.cards(["sunwake", "mosslight", "slipstream", "nightfall"])) ?? [] }
    }

    @ViewBuilder
    private var content: some View {
        switch part {
        case .posts:
            sample("shared game", 0, .game, .none, .play)
            sample("play invite, new", 1, .invite, .playInvite, .interest(on: false, count: 0), faces: 1)
            sample("play invite, you are in", 1, .invite, .playInvite, .interest(on: true, count: 3), faces: 2, waits: true)
            sample("your own invite", 3, .invite, .playInvite, .manage(count: 5, hasRoom: false), faces: 1)
        case .rooms:
            sample("open", 2, .room, .roomInvite, .join(room: "a", guest: false, approval: false), room: room(5, of: 8), faces: 3)
            sample("the host decides", 0, .room, .roomInvite, .join(room: "a", guest: false, approval: true), room: room(2, of: 8), faces: 2)
            sample("full", 1, .room, .roomInvite, .full, room: room(4, of: 4), faces: 4)
            sample("you are playing", 3, .room, .roomInvite, .back, room: room(3, of: 8), faces: 1)
        case .ended:
            sample("over after a day", 1, .invite, .inviteEnded, .view)
            sample("the room is closed", 2, .room, .roomEnded, .view)
            sample("without an account", 0, .game, .none, .signIn)
            GalleryGroup("the game is gone") {
                UnreadGameCard(ref: GameRef(id: "gone"), isLoading: false, isCompact: false) {}
            }
        case .chats:
            sample("game", 0, .game, .none, .play, place: .message)
            sample("room", 2, .room, .roomInvite, .join(room: "a", guest: false, approval: false), place: .message, room: room(5, of: 8), faces: 3)
            sample("your room, nobody came yet", 2, .room, .roomInvite, .back, place: .message, room: room(1, of: 8), faces: 1, wait: .waiting)
            sample("your room, Maya is there", 2, .room, .roomInvite, .back, place: .message, room: room(3, of: 8), faces: 3, wait: .joined)
            sample("your invitation, no answer yet", 1, .invite, .playInvite, .play, place: .message, wait: .waiting)
            sample("in the composer", 1, .invite, .playInvite, .none, place: .draft)
        }
    }

    private func sample(_ title: String, _ game: Int, _ kind: GameShareKind, _ label: GameCardState.Label, _ action: GameCardState.Action,
                        place: GameCardState.Place = .post(createdAt: .now), room: Room? = nil, faces: Int = 0, waits: Bool = false,
                        wait: InviteWait? = nil) -> some View {
        let count = if case .interest(_, let count) = action { count } else if case .manage(let count, _) = action { count } else { 0 }
        let facts = InviteCardFacts(ref: GameRef(games[game], kind: kind), place: place, game: games[game], room: room,
                                    state: GameCardState(label: label, action: action), wait: wait)
        return GalleryGroup(title) {
            InviteCardBody(facts: facts, faces: RoomCluster.faces(Array(people.prefix(faces)), occupied: room?.occupied ?? (faces > 0 ? 1 + count : 0)),
                           isCompact: place == .message, waits: waits, perform: { _ in }, open: {})
        }
    }

    private var people: [RoomFace] {
        ["sana", "kenji", "maya", "leo"].map {
            RoomFace(isHost: $0 == "sana", username: $0, displayName: $0.capitalized,
                     avatarUrl: "https://demo.onvo.local/cdn/static/demo/profile/\($0).webp")
        }
    }

    private func room(_ occupied: Int, of capacity: Int) -> Room {
        Room(RoomListing(id: "a", name: "Friday night", capacity: capacity, occupied: occupied, playing: occupied, requiresApproval: false,
                         locked: false, allowGuests: true, creatorCountry: "SE", allowedCountries: []))
    }
}

private extension InviteCardFacts {
    init(ref: GameRef, place: GameCardState.Place, game: Game, room: Room?, state: GameCardState, wait: InviteWait?) {
        self.ref = ref
        self.place = place
        self.game = game
        self.room = room
        self.state = state
        self.wait = wait.map { ($0, "Maya") }
        people = nil
        isUnknown = false
    }
}
#endif
