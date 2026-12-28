import SwiftUI

/// Rooms that play this game right now, and the way to open one.
struct GameRoomsSection: View {
    let game: Game
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(RoomBoard.self) private var board
    /// The rest is one tap away.
    private static let shown = 2

    private var state: LoadState<[Room]> { board.rooms[game.id] ?? .loading }

    /// Rooms somebody can enter come first. The directory uses the same order.
    private var rooms: [Room] {
        RoomEntry.arranged((state.value ?? []).map { RoomEntry(game: game.id, version: game.version, room: $0) }).map(\.room)
    }

    var body: some View {
        let rooms = rooms
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(tr("rooms.title"), count: rooms.isEmpty ? nil : rooms.count) {
                if !rooms.isEmpty {
                    OnvoButton(tr("rooms.create"), icon: .plus, kind: .secondary, size: .small, action: host)
                }
            }
            if case .failed = state {
                InfoNote(tr("rooms.error"), icon: .alert, actionTitle: tr("rooms.retry")) {
                    Task { await board.refresh(game.id) }
                }
            } else if state.value == nil, !game.isLink {
                SkeletonList(2) { SkeletonRow(avatar: 0) }.padding(.horizontal, -OnvoSpacing.page)
            } else if rooms.isEmpty {
                invitation
            } else {
                if !app.isMember, !game.allowsGuests { Hint(tr("rooms.game.signIn"), icon: .lock) }
                list(rooms)
            }
        }
        .onvoAnimation(value: rooms)
    }

    private func list(_ rooms: [Room]) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            ForEach(rooms.prefix(Self.shown)) { room in
                RoomCard(room: RoomItem(game: game, room: room, people: board.faces[room.id]), style: .row, showsGame: false)
            }
            if rooms.count > Self.shown {
                OnvoButton(tr("rooms.seeAllCount", ["count": rooms.count]), kind: .secondary, size: .regular, fullWidth: true) {
                    router.open(.rooms(GameTarget(game)))
                }
            }
        }
        .roomReports()
    }

    /// Nobody plays together yet, so the card says how to start.
    private var invitation: some View {
        Card {
            Text(invitationText)
                .onvoFont(.callout)
                .foregroundStyle(OnvoColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            OnvoButton(tr(app.isMember ? "rooms.create" : "rooms.signInToHost"), icon: .plus, kind: .secondary, action: host)
        }
    }

    private var invitationText: String {
        guard game.isLink else { return tr("rooms.game.empty") }
        return tr(app.isMember ? "rooms.game.link.host" : "rooms.game.link.signIn")
    }

    private func host() {
        router.asMember(.host) { [router, game] in router.present(.createRoom(GameTarget(game))) }
    }
}
