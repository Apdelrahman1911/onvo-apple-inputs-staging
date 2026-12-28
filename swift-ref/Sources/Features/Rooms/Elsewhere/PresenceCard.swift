import SwiftUI

/// The public room somebody plays in right now, as one line before the first post of their profile. There is
/// nothing to see, and no placeholder, while they play in none.
struct PresenceCard: View {
    let handle: String

    @Environment(RoomBoard.self) private var board
    @Environment(AppModel.self) private var model
    @Environment(PlayCenter.self) private var play
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The container stays in place, because something has to keep asking.
        VStack(spacing: 0) {
            if let presence = board.presence[handle] {
                card(presence).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity)
        .onvoAnimation(value: board.presence[handle])
        .roomReports()
        .whileVisible(every: 15, id: handle) { await board.refreshPresence(handle) }
    }

    private func card(_ presence: RoomBoard.Presence) -> some View {
        let isOwn = presence.person == model.status?.user.id
        let isInside = play.session?.room?.id == presence.item.id
        let action = RoomAction(presence.item.room, game: presence.item.game, isMember: model.isMember, isInside: isInside)
        let open = { isInside ? play.expand() : model.router.preview(presence.item) }
        return layout {
            HStack(spacing: OnvoSpacing.md) {
                CoverImage(presence.item.game.cover, title: presence.item.game.title, ratio: .square, radius: OnvoRadius.lg)
                    .frame(width: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(status(presence, isOwn: isOwn)) · \(RoomWords.seats(presence.item.room))")
                        .onvoFont(.caption)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .lineLimit(1, large: 2)
                    Text(verbatim: RoomWords.name(presence.item.room))
                        .onvoFont(.headline)
                        .foregroundStyle(OnvoColor.text)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            RoomJoinButton(action: action, isShort: true, tap: open)
        }
        .padding(8)
        .padding(.trailing, 4)
        .cardSurface(radius: OnvoRadius.xxl)
        .contentShape(RoundedRectangle.onvo(OnvoRadius.xxl))
        .onTapGesture(perform: open)
        .roomMenu(presence.item)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(status(presence, isOwn: isOwn)). \(RoomWords.card(presence.item, isInside: isInside))")
        .accessibilityHint(tr("rooms.a11y.open"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, open)
        .roomVoiceMenu(presence.item)
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.md))
            : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
    }

    private func status(_ presence: RoomBoard.Presence, isOwn: Bool) -> String {
        if isOwn { return tr("rooms.state.yours") }
        return tr(presence.isHosting ? "rooms.presence.hosting" : "rooms.presence.playing")
    }
}

/// The same room as a pill, for a bar that stays while the header of the profile scrolls
/// away. It shows what `PresenceCard` found and asks nothing itself.
struct PresencePill: View {
    let handle: String

    @Environment(RoomBoard.self) private var board
    @Environment(AppModel.self) private var model
    @Environment(PlayCenter.self) private var play

    var body: some View {
        if let presence = board.presence[handle] {
            let isInside = play.session?.room?.id == presence.item.id
            let action = RoomAction(presence.item.room, game: presence.item.game, isMember: model.isMember, isInside: isInside)
            RoomJoinButton(action: action, isShort: true) {
                if isInside { play.expand() } else { model.router.preview(presence.item) }
            }
            .accessibilityHint(RoomWords.card(presence.item, isInside: isInside))
        }
    }
}
