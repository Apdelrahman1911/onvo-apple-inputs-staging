import SwiftUI

/// A row of filter chips with one chosen at a time. It scrolls sideways, keeps the chosen
/// chip in view and fades out at both edges.
///
///     ChipBar(selection: $genre, choices: genres.map { Choice($0, $0.title, icon: $0.icon) })
///
/// As the header of a pinned section it needs a background, so rows do not show through:
/// `ChipBar(…).pinnedHeader()`.
struct ChipBar<Value: Hashable>: View {
    @Binding private var selection: Value
    private let choices: [Choice<Value>]
    private let label: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter label: what is being filtered, for VoiceOver.
    init(selection: Binding<Value>, choices: [Choice<Value>], label: String? = nil) {
        _selection = selection
        self.choices = choices
        self.label = label
    }

    var body: some View {
        ScrollViewReader { reader in
            ChipRow {
                ForEach(choices) { choice in
                    Chip(choice.title, icon: choice.icon, count: choice.count, isOn: choice.value == selection) {
                        selection = choice.value
                    }
                    .id(choice.value)
                }
            }
            .onAppear { reader.scrollTo(selection, anchor: .center) }
            // Choices often arrive after the bar is on screen.
            .onChange(of: choices.count) { reader.scrollTo(selection, anchor: .center) }
            .onChange(of: selection) { _, value in
                withAnimation(reduceMotion ? nil : OnvoMotion.layout) { reader.scrollTo(value, anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "")
    }
}

/// The scrolling strip behind `ChipBar`, for chips that switch on and off on their own.
struct ChipRow<Content: View>: View {
    var margin: CGFloat = OnvoSpacing.page
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: OnvoSpacing.sm) { content() }
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .mask { fade }
    }

    /// As wide as the margin, so nothing looks faded while the row is at rest.
    private var fade: some View {
        GeometryReader { proxy in
            // Symmetric, so it looks the same in both writing directions.
            let edge = min(margin / max(proxy.size.width, 1), 0.5)
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: edge),
                                   .init(color: .black, location: 1 - edge), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
    }
}

/// One capsule in a `ChipRow`. Chosen chips are solid ink on light and white on dark.
struct Chip: View {
    private let title: String
    private let icon: OnvoIcon?
    private let count: Int
    private let isOn: Bool
    private let showsClear: Bool
    private let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameter showsClear: ends an active chip with a cross, for filters that a tap removes.
    init(_ title: String, icon: OnvoIcon? = nil, count: Int = 0, isOn: Bool = false, showsClear: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.count = count
        self.isOn = isOn
        self.showsClear = showsClear
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Icon(icon, filled: isOn, size: 17) }
                Text(title)
                    .onvoLabelFont(.meta, weight: .semibold)
                    .lineLimit(1)
                if count > 0 {
                    Text(verbatim: ChoiceCount.text(count))
                        .onvoLabelFont(.caption, weight: .semibold)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(count)))
                        .opacity(0.64)
                }
                if isOn && showsClear { Icon(.close, size: 13) }
            }
            .foregroundStyle(isOn ? OnvoColor.canvas : OnvoColor.text)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(minHeight: 36)
            .background(isOn ? OnvoColor.text : OnvoColor.fill, in: Capsule())
            .frame(minHeight: OnvoSize.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.95))
        .opacity(isEnabled ? 1 : 0.42)
        .onvoAnimation(OnvoMotion.control, value: isOn)
        .accessibilityLabel(title)
        .accessibilityValue(count > 0 ? Text(verbatim: "\(count)") : Text(verbatim: ""))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension View {
    /// For the header of a pinned section: covers the rows that scroll underneath.
    func pinnedHeader() -> some View {
        padding(.vertical, OnvoSpacing.xs)
            .frame(maxWidth: .infinity)
            .background(OnvoColor.canvas)
    }
}
