import SwiftUI

/// The card in a feed, a chat or a composer: the art in its own shape, which melts into its colors at the lower
/// end, where the words and the one button stand. A room shows who is in it, an invitation who wants to play.
struct InviteCardBody: View {
    let facts: InviteCardFacts
    let faces: [RoomCluster.Face]
    /// In a chat bubble the button goes below the text.
    let isCompact: Bool
    let waits: Bool
    let perform: (GameCardState.Action) -> Void
    /// The room when it is open, and the game otherwise.
    let open: () -> Void

    private var radius: CGFloat { isCompact ? OnvoRadius.bubble : OnvoRadius.xl }
    /// Width by height: the shape of the art, and a little more where the button has a line of its own.
    private var aspect: CGFloat { isCompact && hasButton ? 1.4 : CoverRatio.wide.value }
    private var hasButton: Bool { facts.state.action != .none && !startsHere }
    private var startsHere: Bool { facts.state.action == .play }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            card
            if waits, case .interest(on: true, _) = facts.state.action {
                Hint(tr("invite.wait"), icon: .bell).transition(.opacity)
            }
        }
        .frame(maxWidth: isCompact ? 280 : 480, alignment: .leading)
        .disabled(facts.place == .draft && facts.state.action == .none)
        .onvoAnimation(OnvoMotion.control, value: waits)
        .accessibilityElement(children: .contain)
    }

    private var card: some View {
        Button(action: open) {
            Color.clear
                .aspectRatio(aspect, contentMode: .fit)
                // In a reply the card is narrow, and the button goes below the words.
                .frame(minHeight: hasButton ? 176 : nil)
                .overlay { MeltingArt(facts.art, title: facts.gameTitle, aspect: aspect, start: 0.36) }
                .overlay(alignment: .topLeading) {
                    if let badge = facts.badge {
                        FactPill(badge.icon, badge.text, surface: .onArt).padding(isCompact ? OnvoSpacing.sm : 10)
                    }
                }
                .onvoCorners(radius)
                .artEdge(radius)
                .modifier(StartsHere(game: startsHere ? facts.ref.id : nil))
                // The art lets touches through, and all of the card has to take them.
                .contentShape(RoundedRectangle.onvo(radius))
        }
        .buttonStyle(.pressable)
        .accessibilityHidden(true)
        // Next to the button and not inside it, so that each keeps its own touches.
        .overlay(alignment: .bottom) { below }
        .foregroundStyle(.white)
        // White words stand on dark colors in both themes.
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var below: some View {
        Group {
            if isCompact, !startsHere {
                stacked
            } else {
                // "Request to join" in a narrow thread would leave no room for the title.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: OnvoSpacing.md) {
                        words.frame(minWidth: 130, idealWidth: 130, maxWidth: .infinity, alignment: .leading)
                        button(isWide: false)
                    }
                    stacked
                }
            }
        }
        .padding(isCompact ? OnvoSpacing.md : 14)
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 10) {
            words.frame(maxWidth: .infinity, alignment: .leading)
            button(isWide: true)
        }
    }

    @ViewBuilder
    private func button(isWide: Bool) -> some View {
        if startsHere {
            // The same button as on the cards of the Store.
            Button { perform(.play) } label: {
                Icon(.play, filled: true, size: 20)
                    .foregroundStyle(.black)
                    .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                    .background(.white, in: Circle())
            }
            .buttonStyle(PressableButtonStyle(scale: 0.88))
            .accessibilityLabel(tr("invite.card.play"))
        } else {
            InviteCardButton(action: facts.state.action, fullWidth: isWide, isPlainGame: facts.ref.kind == .game, showsCount: false,
                             perform: perform)
        }
    }

    private var words: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                if !faces.isEmpty { RoomFaces(faces, country: facts.room?.creatorCountry, size: 42) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: facts.title)
                        .onvoFont(isCompact || facts.room != nil ? .headline : .title2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    line.foregroundStyle(.white.opacity(0.8))
                }
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel([facts.badge?.text, facts.title, facts.players ?? facts.detail].compactMap { $0 }.joined(separator: ", "))
        }
        .buttonStyle(.pressable)
    }

    @ViewBuilder
    private var line: some View {
        if let players = facts.players {
            Text(verbatim: players).onvoFont(.meta).monospacedDigit().lineLimit(1).contentTransition(.numericText())
        } else if facts.room == nil, let game = facts.game {
            HStack(spacing: 6) {
                Avatar(url: game.creatorProfile.avatarUrl, name: GamePageText.creatorName(game), size: 22)
                MemberName(GamePageText.creatorName(game), badges: game.creatorProfile.badgeMarks, style: .label, weight: .regular)
                if facts.badge == nil { GameScore(game: game).fixedSize() }
            }
        } else if let detail = facts.detail {
            // Next to a wide button the seats matter more than the game, which is in the picture.
            ViewThatFits(in: .horizontal) {
                Text(verbatim: detail).fixedSize()
                if let room = facts.room { Text(verbatim: RoomWords.standing(room, of: nil)).fixedSize() }
                Text(verbatim: detail)
            }
            .onvoFont(.meta)
            .monospacedDigit()
            .lineLimit(1)
        }
    }
}

/// "Play invite", "Room invite · 5/8", "Invite ended".
struct InviteStatusLine: View {
    let text: String
    let icon: OnvoIcon
    let isOpen: Bool

    var body: some View {
        HStack(spacing: 5) {
            Icon(icon, filled: true, size: 15)
            Text(verbatim: text)
                .onvoLabelFont(.caption, weight: .semibold)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .foregroundStyle(isOpen ? OnvoColor.accent : OnvoColor.textSecondary)
        .onvoAnimation(OnvoMotion.control, value: text)
    }
}

/// Only a cover that can start the game is where the player grows out of.
private struct StartsHere: ViewModifier {
    let game: String?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let game { content.playerOrigin(game) } else { content }
    }
}

/// A pasted link whose game is not known yet, or can not be read.
struct UnreadGameCard: View {
    let ref: GameRef
    let isLoading: Bool
    let isCompact: Bool
    let retry: () -> Void

    var body: some View {
        Group {
            if isLoading {
                SkeletonGameCard().skeleton()
            } else {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    InviteStatusLine(text: tr("invite.card.missing"), icon: .alert, isOpen: false)
                    if let address {
                        Link(destination: address) {
                            Text(verbatim: OnvoFormat.leftToRight(address.absoluteString))
                                .onvoFont(.meta)
                                .foregroundStyle(OnvoColor.accent)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                                .touchHeight(from: 20)
                        }
                    }
                    OnvoButton(tr("rooms.retry"), icon: .refresh, kind: .secondary, action: retry)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(isCompact ? OnvoSpacing.md : OnvoSpacing.lg)
        .cardSurface(radius: isCompact ? OnvoRadius.bubble : OnvoRadius.card, isRaised: isCompact)
        .frame(maxWidth: isCompact ? 280 : 480)
    }

    private var address: URL? {
        let room = ref.room.map { SharePlan.RoomFacts(id: $0) }
        return SharePlan(game: ref.id, isMultiplayer: ref.kind == .invite, room: room).address()
    }
}
