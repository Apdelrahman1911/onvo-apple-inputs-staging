import SwiftUI

/// How a game goes to a person or a group.
enum GameSending: Equatable {
    /// A new room is opened, and its invitation goes to them.
    case newRoom
    /// The room of this game that the person sits in already.
    case ownRoom(Room)
    /// The game alone.
    case game
}

/// Asks before a game with rooms goes out: play it together, or only show it. Without the question each side would open a
/// room of its own.
struct SendGameSheet: View {
    let game: Game
    /// The person or the group.
    let name: String
    let onAnswer: (GameSending) -> Void
    @Environment(PlayCenter.self) private var play
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var height: CGFloat = 420

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                SheetHeader(tr("invite.sendTo", ["name": name]))
                VStack(spacing: 10) {
                    GameBanner(game, name: PlayerText.title(of: game), note: GameLine.facts(game)) { Spacer(minLength: 0) }
                        .padding(.bottom, OnvoSpacing.xs)
                    if let room = play.ownRoom(of: game.id) {
                        choice(.ownRoom(room), .door, tr("invite.how.ownRoom"), room.name, isMain: true)
                    } else {
                        choice(.newRoom, .door, tr("invite.how.room"), tr("invite.how.room.note", ["name": name]), isMain: true)
                    }
                    choice(.game, .games, tr("invite.how.game"), tr("invite.how.game.note"), isMain: false)
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.lg)
            }
            .readableWidth()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationBackground(OnvoColor.sheet)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.height(height)])
        .presentationDragIndicator(.visible)
    }

    private func choice(_ answer: GameSending, _ icon: OnvoIcon, _ title: String, _ note: String, isMain: Bool) -> some View {
        Button {
            Haptics.play(.select)
            dismiss()
            onAnswer(answer)
        } label: {
            HStack(spacing: 14) {
                Icon(icon, filled: isMain, size: 22)
                    .foregroundStyle(isMain ? OnvoColor.onAction : OnvoColor.text)
                    .frame(width: 46, height: 46)
                    .background(isMain ? OnvoColor.action : OnvoColor.fill, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text)
                    Text(verbatim: note).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
            .padding(14)
            .frame(minHeight: 74)
            .cardSurface(isRaised: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .combine)
    }
}

extension PlayCenter {
    /// The room of this game that this device sits in. Nobody needs a second one.
    func ownRoom(of game: Game.ID) -> Room? {
        guard let session, session.game.id == game, let room = session.room else { return nil }
        return Room(room.listing)
    }
}
