import SwiftUI

/// Things side by side, or below each other when large text leaves no room.
struct AdaptiveRow<Content: View>: View {
    var spacing = OnvoSpacing.sm
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
            : AnyLayout(HStackLayout(spacing: spacing))
        layout(content)
    }
}

/// A row that shows and hides what belongs to it, right below.
struct DisclosureRow: View {
    let title: String
    let icon: OnvoIcon
    var value: String?
    @Binding var isOpen: Bool

    var body: some View {
        Button { isOpen.toggle() } label: {
            OnvoRow(title, icon: icon, value: value) {
                Icon(isOpen ? .chevronUp : .chevronDown, size: 18).foregroundStyle(OnvoColor.textTertiary)
            }
        }
        .buttonStyle(.row)
        .accessibilityValue(tr(isOpen ? "player.a11y.open" : "player.a11y.closed"))
    }
}

/// One of a few big choices. The chosen one wears the lemon ring.
struct ChoiceTile<Label: View>: View {
    let isOn: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            label()
                .foregroundStyle(OnvoColor.text)
                .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .cardSurface(radius: OnvoRadius.xl, isRaised: true)
                .overlay(RoundedRectangle.onvo(OnvoRadius.xl).strokeBorder(isOn ? OnvoColor.ring : .clear, lineWidth: 2))
                .contentShape(RoundedRectangle.onvo(OnvoRadius.xl))
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension View {
    /// Says at the lower edge why a command failed. The switch or button that sent it can be
    /// anywhere on a long page, and a message at the top would be out of sight.
    func commandError(_ control: RoomControlModel) -> some View { modifier(CommandError(control: control)) }
}

private struct CommandError: ViewModifier {
    let control: RoomControlModel
    private static let lifetime = Duration.seconds(6)

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let error = control.error {
                    InfoNote(error, icon: .alert, tone: .danger)
                        .background(OnvoColor.sheet, in: RoundedRectangle.onvo(OnvoRadius.xl))
                        .padding(.horizontal, OnvoSpacing.page)
                        .padding(.vertical, OnvoSpacing.sm)
                        .onTapGesture { control.clearError() }
                        .accessibilityElement(children: .combine)
                        .accessibilityAction(named: tr("common.close")) { control.clearError() }
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .onvoAnimation(OnvoMotion.control, value: control.error)
            .task(id: control.error) {
                guard control.error != nil, (try? await Task.sleep(for: Self.lifetime)) != nil else { return }
                control.clearError()
            }
    }
}
