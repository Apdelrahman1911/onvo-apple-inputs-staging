import SwiftUI

/// The microphone over the game, in the bar and in the now-playing bar.
struct MicButton: View {
    let state: MicState
    let voice: VoiceModel
    /// White over the game, the text color in the app.
    var idleColor: Color = .white
    let action: () -> Void

    var body: some View {
        if state != .hidden {
            Button(action: action) {
                Icon(state == .live || state == .plus ? .mic : .micOff, filled: state == .live, size: 21)
                    .foregroundStyle(color)
                    .frame(width: 36, height: 36)
                    .background { if state == .live { Circle().fill(OnvoColor.lemon) } }
                    .background { if state == .live { LevelRing(voice: voice) } }
                    .overlay(alignment: .topTrailing) { if state == .plus { PlusMark() } }
                    .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle(scale: 0.88))
            .disabled(state == .listenOnly)
            .onvoAnimation(OnvoMotion.pop, value: state)
            .accessibilityLabel(label)
            .accessibilityAddTraits(state == .live ? .isSelected : [])
            .accessibilityShowsLargeContentViewer { Label(label, onvo: .mic) }
            .sensoryFeedback(trigger: state) { old, new in
                if new == .live { return .impact(flexibility: .rigid, intensity: 0.7) }
                return old == .live ? .impact(weight: .light) : nil
            }
        }
    }

    private var color: Color {
        switch state {
        case .live: OnvoColor.onAction
        case .opening: OnvoColor.warning
        case .listenOnly: idleColor.opacity(0.5)
        case .off, .plus, .hidden: idleColor
        }
    }

    private var label: String {
        switch state {
        case .plus: tr("player.voice.plusLabel")
        case .listenOnly: tr("player.voice.listenOnly")
        case .live: tr("player.voice.muteLabel")
        case .opening: tr("player.voice.cancelLabel")
        case .off, .hidden: tr("player.voice.turnOnLabel")
        }
    }
}

/// How loud the player is right now, around their microphone. A view of its own, because it changes
/// twelve times a second.
struct LevelRing: View {
    let voice: VoiceModel

    var body: some View {
        VoiceAura(source: .level(voice.level))
            // Loudness is only measured while somebody looks at it.
            .task { await voice.watchLevel() }
            .accessibilityHidden(true)
    }
}

private struct PlusMark: View {
    var body: some View {
        Icon(.plus, size: 9)
            .foregroundStyle(OnvoColor.onAction)
            .frame(width: 13, height: 13)
            .background(OnvoColor.lemon, in: Circle())
            .padding(.top, 3)
            .padding(.trailing, 1)
    }
}
