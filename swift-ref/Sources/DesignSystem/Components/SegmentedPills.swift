import SwiftUI

/// One option of `SegmentedPills`, `ChipBar` or `PlainTabs`.
struct Choice<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var icon: OnvoIcon?
    /// Shown next to the title when it is above zero.
    var count: Int
    /// A short lemon remark, such as "17% off".
    var note: String?

    var id: Value { value }

    init(_ value: Value, _ title: String, icon: OnvoIcon? = nil, count: Int = 0, note: String? = nil) {
        self.value = value
        self.title = title
        self.icon = icon
        self.count = count
        self.note = note
    }
}

/// Two to four options side by side. The chosen one sits on a solid capsule that slides
/// to the next choice.
///
///     SegmentedPills(selection: $section, choices: [Choice(.store, tr("games.store")), …])
///
/// `.compact` fits a navigation bar. `.regular` is for pages and forms, where the options
/// stack at accessibility text sizes.
struct SegmentedPills<Value: Hashable>: View {
    enum Size {
        case compact, regular

        fileprivate var segmentHeight: CGFloat { self == .compact ? 32 : 40 }
        fileprivate var inset: CGFloat { self == .compact ? 14 : 18 }
        fileprivate var font: OnvoTextStyle { self == .compact ? .meta : .label }
    }

    @Binding private var selection: Value
    private let choices: [Choice<Value>]
    private let size: Size
    private let fullWidth: Bool
    private let label: String?
    @Namespace private var segments
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - fullWidth: gives every option the same share of the available width.
    ///   - label: what is being chosen, for VoiceOver.
    init(selection: Binding<Value>, choices: [Choice<Value>], size: Size = .regular,
         fullWidth: Bool = false, label: String? = nil) {
        _selection = selection
        self.choices = choices
        self.size = size
        self.fullWidth = fullWidth
        self.label = label
    }

    var body: some View {
        layout {
            ForEach(choices) { choice in
                Button { selection = choice.value } label: { segment(choice) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(choice.value == selection ? .isSelected : [])
                    .accessibilityShowsLargeContentViewer { Text(choice.title) }
            }
        }
        .background { slidingPill }
        .padding(3)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(isStacked ? OnvoRadius.card : OnvoRadius.pill))
        // A bar cannot grow with the text, so there the large content viewer helps out.
        .dynamicTypeSize(...(size == .compact ? .xxxLarge : .accessibility5))
        .opacity(isEnabled ? 1 : 0.42)
        .onvoAnimation(OnvoMotion.control, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "")
    }

    /// Words matter more than icons when large text has to share one line.
    private var showsIcons: Bool { isStacked || typeSize < .xxLarge }

    private var isStacked: Bool { size == .regular && typeSize.isAccessibilitySize }

    private var layout: AnyLayout {
        isStacked ? AnyLayout(VStackLayout(spacing: 3)) : AnyLayout(HStackLayout(spacing: 3))
    }

    /// One capsule for all options. It takes the frame of whichever segment is chosen.
    @ViewBuilder
    private var slidingPill: some View {
        if choices.contains(where: { $0.value == selection }) {
            Capsule()
                .fill(OnvoColor.text)
                .matchedGeometryEffect(id: selection, in: segments, isSource: false)
                // A new identity per choice makes it fade in place instead of sliding.
                .id(reduceMotion ? AnyHashable(selection) : AnyHashable(true))
        }
    }

    private func segment(_ choice: Choice<Value>) -> some View {
        let isSelected = choice.value == selection
        return HStack(spacing: 6) {
            if showsIcons, let icon = choice.icon { Icon(icon, filled: isSelected, size: 17) }
            Text(choice.title)
                .onvoLabelFont(size.font, weight: .semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let note = choice.note { ChoiceNote(note) }
            if choice.count > 0 { ChoiceNote(ChoiceCount.text(choice.count)) }
        }
        .foregroundStyle(isSelected ? OnvoColor.canvas : OnvoColor.textSecondary)
        // Equal shares already leave air around short titles and are tight for long ones.
        .padding(.horizontal, fullWidth ? 8 : size.inset)
        .frame(maxWidth: fullWidth || isStacked ? .infinity : nil, minHeight: size.segmentHeight)
        .matchedGeometryEffect(id: choice.value, in: segments)
        .touchHeight(from: size.segmentHeight)
    }
}

/// A small lemon mark inside a segment. Unlike `CountBadge` it has no outline, because it
/// sits next to the text and not on a corner.
private struct ChoiceNote: View {
    private let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(verbatim: text)
            .onvoLabelFont(.caption, weight: .bold)
            .monospacedDigit()
            .contentTransition(.numericText())
            .lineLimit(1)
            .foregroundStyle(OnvoColor.onAction)
            .padding(.horizontal, 6)
            .frame(minWidth: 18, minHeight: 18)
            .background(OnvoColor.action, in: Capsule())
            .fixedSize()
    }
}

enum ChoiceCount {
    /// Counts next to a title stay short.
    static func text(_ count: Int) -> String { count > 99 ? OnvoFormat.leftToRight("99+") : "\(count)" }
}

extension View {
    /// Gives a control that is `height` tall a 44-point touch target. Its place in the
    /// layout does not change.
    func touchHeight(from height: CGFloat) -> some View {
        let extra = max(0, (OnvoSize.touch - height) / 2)
        return padding(.vertical, extra).contentShape(Rectangle()).padding(.vertical, -extra)
    }
}
