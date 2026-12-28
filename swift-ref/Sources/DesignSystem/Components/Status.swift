import SwiftUI

/// One short fact with an icon: "1–8 players", "43 plays", "5/8".
struct FactPill: View {
    enum Surface {
        /// Icon and text only, for a line of facts under a title.
        case plain
        case fill
        /// A dark capsule that stays readable over any cover.
        case onArt
    }

    private let icon: OnvoIcon?
    private let text: String
    private let surface: Surface

    init(_ icon: OnvoIcon?, _ text: String, surface: Surface = .fill) {
        self.icon = icon
        self.text = text
        self.surface = surface
    }

    var body: some View {
        HStack(spacing: 5) {
            if let icon { Icon(icon, filled: true, size: 15).opacity(0.8) }
            Text(text)
                .onvoLabelFont(surface == .plain ? .meta : .caption, weight: surface == .plain ? .regular : .semibold)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
        }
        .foregroundStyle(surface == .onArt ? .white : OnvoColor.text)
        .modifier(PillSurface(surface: surface))
        .accessibilityElement(children: .combine)
    }
}

private struct PillSurface: ViewModifier {
    let surface: FactPill.Surface

    @ViewBuilder
    func body(content: Content) -> some View {
        switch surface {
        case .plain: content
        case .fill: content.pillPadding().background(OnvoColor.fill, in: Capsule())
        case .onArt: content.pillPadding().background(.black.opacity(0.62), in: Capsule())
        }
    }
}

private extension View {
    func pillPadding() -> some View {
        padding(.horizontal, 10).padding(.vertical, 4).frame(minHeight: 26)
    }
}

/// The state of a game, a room or an invitation.
struct StatusChip: View {
    enum Kind: String, CaseIterable, Identifiable {
        case draft, inReview, changesRequested, approved, live, unpublished
        case new, full, closed, ended, expired, pending

        var id: Self { self }
    }

    private let kind: Kind
    private let isOnArt: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter isOnArt: for a chip that sits on a cover.
    init(_ kind: Kind, isOnArt: Bool = false) {
        self.kind = kind
        self.isOnArt = isOnArt
    }

    var body: some View {
        HStack(spacing: 5) {
            if kind == .live {
                LiveDot(color: isOnArt ? OnvoColor.lemon : OnvoColor.ring)
            }
            Text(tr("ui.status.\(kind.rawValue)"))
                .onvoLabelFont(.caption, weight: .semibold)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
        }
        .foregroundStyle(colors.text)
        .pillPadding()
        .background(colors.surface, in: Capsule())
        // One line that never shrinks, until large text would push it off the screen.
        .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var colors: (text: Color, surface: Color) {
        if kind == .new { return (OnvoColor.onAction, OnvoColor.action) }
        if isOnArt { return (.white, .black.opacity(0.62)) }
        return switch kind {
        case .live, .approved: (OnvoColor.accent, OnvoColor.accentSoft)
        case .inReview, .pending: (OnvoColor.warning, OnvoColor.warning.opacity(0.14))
        case .changesRequested: (OnvoColor.danger, OnvoColor.dangerSoft)
        default: (OnvoColor.textSecondary, OnvoColor.fill)
        }
    }
}

/// A dot that breathes while something is happening right now. Still with Reduce Motion.
struct LiveDot: View {
    var color: Color = OnvoColor.ring
    var size: CGFloat = 7
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .background { halo }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var halo: some View {
        let ring = Circle().fill(color)
        if reduceMotion {
            ring.scaleEffect(1.7).opacity(0.28)
        } else {
            ring.phaseAnimator([false, true]) { ring, isWide in
                ring.scaleEffect(isWide ? 2.1 : 1.2).opacity(isWide ? 0.12 : 0.42)
            } animation: { _ in .easeInOut(duration: 1.1) }
        }
    }
}

/// Taken and all seats of a room, as numbers.
struct SeatMeter: View {
    private let used: Int
    private let total: Int

    init(used: Int, total: Int) {
        self.total = max(total, 0)
        self.used = min(max(used, 0), self.total)
    }

    var body: some View {
        HStack(spacing: 5) {
            Icon(.people, filled: true, size: 15)
            // A fraction reads used/total in both writing directions.
            Text(verbatim: "\u{2066}\(used)/\(total)\u{2069}")
                .onvoLabelFont(.caption, weight: .semibold)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(used)))
        }
        // A full room is not something to act on.
        .foregroundStyle(used == total ? OnvoColor.textTertiary : OnvoColor.textSecondary)
        .onvoAnimation(OnvoMotion.control, value: used)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("ui.seats", ["used": used, "total": total]))
    }
}

extension View {
    /// Reads a problem aloud when it appears. It often stands far from the button that was
    /// tapped, where VoiceOver would not find it.
    func speaks(_ problem: String?) -> some View {
        onChange(of: problem, initial: true) {
            guard let problem else { return }
            AccessibilityNotification.Announcement(problem).post()
        }
    }
}

/// A line of help below a control.
struct Hint: View {
    enum Tone { case neutral, success, warning, danger }

    private let text: String
    private let icon: OnvoIcon?
    private let tone: Tone

    init(_ text: String, icon: OnvoIcon? = nil, tone: Tone = .neutral) {
        self.text = text
        self.icon = icon
        self.tone = tone
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let icon {
                // An image has no baseline of its own. This lines its middle up with the text.
                Icon(icon, size: 16).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
            }
            Text(text).onvoFont(.meta).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(color)
        .accessibilityElement(children: .combine)
        .speaks(tone == .danger ? text : nil)
    }

    private var color: Color {
        switch tone {
        case .neutral: OnvoColor.textSecondary
        case .success: OnvoColor.success
        case .warning: OnvoColor.warning
        case .danger: OnvoColor.danger
        }
    }
}
