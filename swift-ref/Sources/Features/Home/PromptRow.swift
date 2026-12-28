import SwiftUI

/// The invitation to write something, with the two things one can add right away.
struct PromptRow: View {
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        HStack(spacing: 10) {
            face
            layout {
                Button { router.present(.compose(ComposeDraft())) } label: {
                    Text(tr("feed.prompt.text"))
                        .onvoLabelFont(.callout)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, minHeight: OnvoSize.touch, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(tr("shell.compose"))
                HStack(spacing: 0) {
                    IconButton(.image, label: tr("replyModal.attach"), size: 38) {
                        router.present(.compose(ComposeDraft(startsWithPhotos: true)))
                    }
                    // The picker has the open rooms too.
                    ShareGameButton(icon: .games, title: tr("feed.prompt.game"), allowsRooms: true)
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .cardSurface()
    }

    private var face: some View {
        Button { router.select(.you) } label: {
            Avatar(url: app.status?.user.avatarUrl, name: app.status?.user.displayName ?? app.status?.user.username ?? "", size: PostFace.size)
                .touchHeight(from: PostFace.size)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(tr("feed.a11y.profile", ["name": app.status?.user.displayName ?? app.status?.user.username ?? ""]))
    }
}

/// Picks a game or a room first and opens the composer with it.
struct ShareGameButton: View {
    /// As one icon in a row, or as a button with words.
    enum Look { case icon, words }

    let icon: OnvoIcon
    let title: String
    let allowsRooms: Bool
    /// The section the picker opens with.
    var first = GamePickerModel.Section.games
    var look = Look.icon

    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router
    @State private var isPicking = false
    @State private var picked: GameRef?

    var body: some View {
        Group {
            switch look {
            case .icon: IconButton(icon, label: title, size: 38) { isPicking = true }
            case .words: OnvoButton(title, icon: icon, kind: .secondary) { isPicking = true }
            }
        }
        // The composer can only open once this sheet has gone.
        .sheet(isPresented: $isPicking, onDismiss: compose) {
            GamePicker(title, allowsRooms: allowsRooms, first: first) { picked = $0 }
        }
    }

    private func compose() {
        guard let ref = picked else { return }
        picked = nil
        Task {
            do {
                let game = try await app.api.games.card(ref.id)
                let room = ref.room.map { GameShareRoom(id: $0, name: game.manifest.title) }
                router.present(.compose(ComposeDraft(game: game, room: room, kind: ref.kind)))
            } catch {
                PostFailure.show(error)
            }
        }
    }
}
