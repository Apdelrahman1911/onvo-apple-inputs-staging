import SwiftUI

/// The invitation on a story: a panel of material over the art of the game.
struct StoryInvitePanel: View {
    let facts: InviteCardFacts
    let isMember: Bool
    let waits: Bool
    let perform: (GameCardState.Action) -> Void
    let openGame: () -> Void
    let openCreator: () -> Void

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            VStack(spacing: 2) {
                if let status = facts.status {
                    HStack(spacing: 5) {
                        Icon(status.icon, filled: true, size: 16)
                        Text(verbatim: status.text).onvoLabelFont(.meta, weight: .semibold).monospacedDigit()
                    }
                    .foregroundStyle(facts.isOpen ? OnvoColor.lemon : .white.opacity(0.72))
                    .accessibilityElement(children: .combine)
                }
                Button(action: openGame) {
                    Text(verbatim: facts.gameTitle)
                        .onvoFont(.title2)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .touchHeight(from: 28)
                }
                .buttonStyle(.pressable)
                if let creator = facts.creator {
                    Button(action: openCreator) {
                        Text(verbatim: OnvoFormat.leftToRight("@\(creator)"))
                            .onvoFont(.meta)
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                            .touchHeight(from: 32)
                    }
                    .buttonStyle(.pressable)
                }
            }
            InviteCardButton(action: facts.state.action, isPlainGame: facts.ref.kind == .game, perform: perform)
            if let hint {
                Text(verbatim: hint).onvoFont(.meta).foregroundStyle(.white.opacity(0.8)).transition(.opacity)
            }
        }
        .multilineTextAlignment(.center)
        .padding(OnvoSpacing.lg)
        .frame(maxWidth: 360)
        .background(.ultraThinMaterial, in: RoundedRectangle.onvo(OnvoRadius.bubble))
        .overlay { RoundedRectangle.onvo(OnvoRadius.bubble).strokeBorder(.white.opacity(0.16), lineWidth: 0.5).allowsHitTesting(false) }
        // It lies on art, which is dark in both themes.
        .environment(\.colorScheme, .dark)
        .onvoAnimation(OnvoMotion.control, value: hint)
        .accessibilityElement(children: .contain)
    }

    private var hint: String? {
        if !isMember, facts.isOpen { return tr("stories.guest.invitePrompt") }
        if waits, case .interest(on: true, _) = facts.state.action { return tr("invite.wait") }
        return nil
    }
}
