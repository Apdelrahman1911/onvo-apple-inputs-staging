import SwiftUI

/// A round button with an icon. Its touch target is at least 44 points at any visual size.
///
///     IconButton(.search, label: tr("shell.search"), surface: .glass) { … }
///     IconButton(.bookmark, label: tr("game.save"), isOn: game.saved) { … }
struct IconButton: View {
    enum Surface {
        case plain, fill, glass, clearGlass
        /// Dark, for a button on a picture that can be as bright as the sky. The same ground as a `FactPill` there.
        case onArt
        /// Solid lemon, for the send button of a field. Gray while there is nothing to send.
        case action
        /// The one lemon button that floats over a page.
        case glassAction
    }

    private let icon: OnvoIcon
    private let label: String
    private let surface: Surface
    private let isOn: Bool
    private let tint: Color?
    private let size: CGFloat
    private let badge: Int
    private let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var growth: CGFloat = 1
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - isOn: draws the solid icon and announces the button as selected.
    ///   - tint: color of the icon while it is on.
    init(_ icon: OnvoIcon, label: String, surface: Surface = .plain, isOn: Bool = false, tint: Color? = nil,
         size: CGFloat = 40, badge: Int = 0, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.surface = surface
        self.isOn = isOn
        self.tint = tint
        self.size = size
        self.badge = badge
        self.action = action
    }

    var body: some View {
        // The circle grows with the icon, up to the point where a bar would overflow.
        let circle = size * min(max(growth, 1), 1.3)
        Button(action: action) {
            Icon(icon, filled: isOn || surface == .action || surface == .glassAction, size: (size * 0.55).rounded())
                .foregroundStyle(foreground)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(width: circle, height: circle)
                .modifier(IconButtonSurface(surface: isResting ? .fill : surface))
                .onvoAnimation(OnvoMotion.control, value: isResting)
                .overlay(alignment: .topTrailing) { CountBadge(badge).padding(.trailing, -4).padding(.top, -2) }
                .frame(minWidth: OnvoSize.touch, minHeight: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
        .accessibilityLabel(label)
        .accessibilityValue(badge > 0 ? Text(verbatim: "\(badge)") : Text(verbatim: ""))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Faded lemon looks like a mistake, so a button that cannot be used yet is gray.
    private var isResting: Bool { !isEnabled && (surface == .action || surface == .glassAction) }

    private var foreground: Color {
        if isResting { return OnvoColor.textTertiary }
        return switch surface {
        case .action, .glassAction: OnvoColor.onAction
        case .clearGlass, .onArt: isOn ? tint ?? .white : .white
        case .plain, .fill, .glass: isOn ? tint ?? OnvoColor.accent : OnvoColor.text
        }
    }
}

private struct IconButtonSurface: ViewModifier {
    let surface: IconButton.Surface

    @ViewBuilder
    func body(content: Content) -> some View {
        switch surface {
        case .plain: content
        case .fill: content.background(OnvoColor.fill, in: Circle())
        case .glass: content.glass(.regular, in: Circle(), interactive: true)
        case .clearGlass: content.glass(.clear, in: Circle(), interactive: true)
        case .onArt: content.background(.black.opacity(0.62), in: Circle())
        case .action: content.background(OnvoColor.action, in: Circle())
        case .glassAction: content.glass(.action, in: Circle(), interactive: true)
        }
    }
}

/// A lemon count, shown only above zero. Large numbers end in a plus.
struct CountBadge: View {
    private let count: Int

    init(_ count: Int) { self.count = count }

    var body: some View {
        if count > 0 {
            Text(verbatim: count > 99 ? OnvoFormat.leftToRight("99+") : "\(count)")
                .onvoLabelFont(.caption, weight: .bold)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(count)))
                .foregroundStyle(OnvoColor.onAction)
                .padding(.horizontal, 5)
                .frame(minWidth: 18, minHeight: 18)
                .background(OnvoColor.action, in: Capsule())
                .overlay(Capsule().strokeBorder(OnvoColor.canvas, lineWidth: 2).padding(-2))
                .fixedSize()
                .transition(.scale.combined(with: .opacity))
                .accessibilityHidden(true)
        }
    }
}
