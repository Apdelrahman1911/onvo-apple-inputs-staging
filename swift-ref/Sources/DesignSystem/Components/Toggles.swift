import SwiftUI

/// The ONVO switch: a lemon track with an ink knob in dark, an ink track with a white knob
/// in light. System switches always have a white knob, which disappears on lemon.
struct OnvoToggleStyle: ToggleStyle {
    enum Arrangement {
        /// Label, space, switch: like the system style.
        case field
        /// For a label that brings its own row padding, see `ToggleRow`.
        case row
    }

    var arrangement: Arrangement = .field

    func makeBody(configuration: Configuration) -> some View {
        OnvoToggleBody(configuration: configuration, arrangement: arrangement)
    }
}

extension ToggleStyle where Self == OnvoToggleStyle {
    static var onvo: OnvoToggleStyle { OnvoToggleStyle() }
    static var onvoRow: OnvoToggleStyle { OnvoToggleStyle(arrangement: .row) }
}

private struct OnvoToggleBody: View {
    let configuration: ToggleStyleConfiguration
    let arrangement: OnvoToggleStyle.Arrangement
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: flip) {
            HStack(spacing: arrangement == .row ? 0 : OnvoSpacing.md) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                SwitchTrack(isOn: configuration.$isOn)
                    .opacity(isEnabled ? 1 : 0.42)
                    .padding(.trailing, arrangement == .row ? OnvoSpacing.lg : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        .accessibilityRepresentation {
            // Announces a real switch. The explicit style keeps this from calling itself.
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }

    private func flip() {
        withOnvoAnimation(OnvoMotion.control) { configuration.isOn.toggle() }
    }
}

private struct SwitchTrack: View {
    @Binding var isOn: Bool
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        Capsule()
            .fill(isOn ? OnvoColor.accent : OnvoColor.switchOff)
            .frame(width: 50, height: 30)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle()
                    .fill(isOn ? OnvoColor.onAccent : .white)
                    .shadow(color: .black.opacity(isOn ? 0 : 0.18), radius: 2, y: 1)
                    .padding(3)
            }
            .onvoAnimation(OnvoMotion.control, value: isOn)
            .highPriorityGesture(slide)
    }

    private var slide: some Gesture {
        DragGesture(minimumDistance: 8).onEnded { value in
            // A finger that is scrolling the page must not flip the switch.
            guard abs(value.translation.width) > abs(value.translation.height) else { return }
            let distance = direction == .rightToLeft ? -value.translation.width : value.translation.width
            isOn = distance > 0
        }
    }
}

private extension OnvoColor {
    /// Darker than a field, so the white knob stands out in light.
    static let switchOff = Color(light: Tone(0xCDD3C5), dark: Tone(0xFFFFFF, 0.24))
}
