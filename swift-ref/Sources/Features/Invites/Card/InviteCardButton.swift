import SwiftUI

/// The one button of a game card. Its place stays the same while the state changes.
struct InviteCardButton: View {
    let action: GameCardState.Action
    var fullWidth = true
    /// A plain game is played, not joined.
    var isPlainGame = false
    /// Off where the card says it next to the button.
    var showsCount = true
    let perform: (GameCardState.Action) -> Void

    var body: some View {
        if let look {
            Button { perform(action) } label: {
                OnvoButtonLabel(look.title, icon: look.icon).contentTransition(.numericText())
            }
            .buttonStyle(.onvo(look.isPrimary ? .primary : .secondary, fullWidth: fullWidth, isLoading: action == .loading))
            .disabled(look.isDisabled)
            .accessibilityHint(look.hint ?? "")
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .onvoAnimation(OnvoMotion.control, value: action)
        }
    }

    private struct Look {
        let title: String
        var icon: OnvoIcon?
        var isPrimary = false
        var isDisabled = false
        var hint: String?
    }

    private var isOn: Bool { if case .interest(on: true, _) = action { true } else { false } }

    private var look: Look? {
        switch action {
        case .none: nil
        case .loading: Look(title: tr("common.loading"), isDisabled: true)
        case .retry: Look(title: tr("rooms.retry"), icon: .refresh)
        case .play: Look(title: tr("invite.card.play"), icon: .play, isPrimary: true)
        case .view: Look(title: tr("invite.card.viewGame"))
        case .signIn: Look(title: tr(isPlainGame ? "games.play.signIn" : "rooms.joinSignIn"), isPrimary: true)
        case .join(_, let guest, let approval):
            Look(title: tr(approval ? "rooms.request" : guest ? "rooms.joinGuest" : "rooms.join"),
                 icon: approval ? .hand : .door, isPrimary: true)
        case .viewRoom: Look(title: tr("invite.card.viewRoom"), icon: .door)
        case .back: Look(title: tr("rooms.back"), icon: .door, isPrimary: true)
        case .locked: Look(title: tr("rooms.state.locked"), icon: .lock, isDisabled: true)
        case .full: Look(title: tr("rooms.state.full"), icon: .people, isDisabled: true)
        case .interest(let on, let count):
            Look(title: Self.counted(on ? InviteText.joined : tr("invite.in"), showsCount ? count : 0), icon: on ? .check : .hand,
                 isPrimary: !on, hint: tr(on ? "stories.game.a11y.undoHint" : "stories.game.a11y.imInHint"))
        case .manage(let count, let hasRoom):
            Look(title: hasRoom || !showsCount ? tr("invite.manage") : InviteText.interest(count),
                 icon: hasRoom || !showsCount ? .settings : .people, isPrimary: !hasRoom && showsCount)
        }
    }

    private static func counted(_ title: String, _ count: Int) -> String {
        count > 0 ? title + " · " + String(count) : title
    }
}

@MainActor
enum InviteText {
    /// The text ends in a drawn check on the web. Here an icon stands before it.
    static var joined: String { tr("invite.joined").replacingOccurrences(of: "✓", with: "").trimmingCharacters(in: .whitespaces) }

    static func interest(_ count: Int) -> String {
        count > 0 ? tr("invite.interested", ["count": count]) : tr("invite.looking")
    }
}
