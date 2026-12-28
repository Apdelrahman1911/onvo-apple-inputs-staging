import SwiftUI

/// The app's button. A view has at most one `.primary`; everything else is quieter.
///
///     OnvoButton("Play now", icon: .play, size: .large, fullWidth: true) { play() }
///     OnvoButton("Follow", size: .small, task: { await model.follow() })
///
/// The `task` form shows a spinner and ignores taps until the work is done.
struct OnvoButton: View {
    private let title: String
    private let icon: OnvoIcon?
    private let kind: OnvoButtonStyle.Kind
    private let size: OnvoButtonStyle.Size
    private let fullWidth: Bool
    private let isLoading: Bool
    private let action: () -> Void
    private let task: (() async -> Void)?
    @State private var isRunning = false

    init(_ title: String, icon: OnvoIcon? = nil, kind: OnvoButtonStyle.Kind = .primary,
         size: OnvoButtonStyle.Size = .regular, fullWidth: Bool = false, isLoading: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.size = size
        self.fullWidth = fullWidth
        self.isLoading = isLoading
        self.action = action
        self.task = nil
    }

    init(_ title: String, icon: OnvoIcon? = nil, kind: OnvoButtonStyle.Kind = .primary,
         size: OnvoButtonStyle.Size = .regular, fullWidth: Bool = false,
         task: @escaping () async -> Void) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.size = size
        self.fullWidth = fullWidth
        self.isLoading = false
        self.action = {}
        self.task = task
    }

    var body: some View {
        Button {
            guard let task else { return action() }
            guard !isRunning else { return }
            isRunning = true
            Task {
                await task()
                isRunning = false
            }
        } label: {
            OnvoButtonLabel(title, icon: icon, size: size)
        }
        .buttonStyle(.onvo(kind, size: size, fullWidth: fullWidth, isLoading: isLoading || isRunning))
    }
}

/// Icon and title as `OnvoButton` draws them. Use it as the label of a `Menu`,
/// `ShareLink` or `NavigationLink` that takes `.buttonStyle(.onvo(…))`.
struct OnvoButtonLabel: View {
    private let title: String
    private let icon: OnvoIcon?
    private let size: OnvoButtonStyle.Size
    private let isFilled: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, icon: OnvoIcon? = nil, isFilled: Bool = true, size: OnvoButtonStyle.Size = .regular) {
        self.title = title
        self.icon = icon
        self.isFilled = isFilled
        self.size = size
    }

    var body: some View {
        HStack(spacing: size == .small ? 6 : 8) {
            if let icon { Icon(icon, filled: isFilled, size: size.iconSize) }
            Text(title)
                .onvoLabelFont(size.textStyle)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.8)
        }
    }
}

struct OnvoButtonStyle: ButtonStyle {
    enum Kind {
        /// Quiet and without an outline, on a header that can have the colors of a picture.
        case onGlow
        /// Lemon with ink. The one thing this view is for.
        case primary
        /// A soft neutral fill.
        case secondary
        /// Text only, for quiet choices next to another button.
        case plain
        case destructive
        /// The strongest neutral: ink on light, white on dark.
        case inverse
        /// White in both themes, for the second thing to do on a header with the colors of a picture.
        case white
        /// For buttons that float over content.
        case glass, glassAction
    }

    enum Size {
        case small, regular, large

        var height: CGFloat {
            switch self {
            case .small: 34
            case .regular: 44
            case .large: 52
            }
        }

        var inset: CGFloat {
            switch self {
            case .small: 14
            case .regular: 18
            case .large: 24
            }
        }

        var textStyle: OnvoTextStyle {
            switch self {
            case .small: .meta
            case .regular: .label
            case .large: .headline
            }
        }

        var iconSize: CGFloat {
            switch self {
            case .small: 16
            case .regular: 19
            case .large: 21
            }
        }
    }

    let kind: Kind
    let size: Size
    let fullWidth: Bool
    let isLoading: Bool

    func makeBody(configuration: Configuration) -> some View {
        OnvoButtonBody(configuration: configuration, style: self)
    }
}

extension ButtonStyle where Self == OnvoButtonStyle {
    static func onvo(_ kind: OnvoButtonStyle.Kind = .primary, size: OnvoButtonStyle.Size = .regular,
                     fullWidth: Bool = false, isLoading: Bool = false) -> OnvoButtonStyle {
        OnvoButtonStyle(kind: kind, size: size, fullWidth: fullWidth, isLoading: isLoading)
    }
}

private struct OnvoButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let style: OnvoButtonStyle
    @Environment(\.isEnabled) private var isEnabled
    @ScaledMetric(relativeTo: .subheadline) private var growth: CGFloat = 1

    var body: some View {
        configuration.label
            .fontWeight(style.size == .small ? .semibold : nil)
            // VoiceOver skips what is fully transparent, and the button would lose its name.
            .opacity(style.isLoading ? 0.011 : 1)
            .overlay {
                if style.isLoading { ProgressView().controlSize(.small).tint(foreground) }
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, style.kind == .plain ? 8 : style.size.inset)
            .frame(maxWidth: style.fullWidth ? .infinity : nil)
            // Room for large text without letting it take over the screen.
            .frame(minHeight: style.size.height * min(max(growth, 1), 1.5))
            .modifier(OnvoButtonSurface(kind: surface, isPressed: configuration.isPressed))
            // A small button still has a 44-point target.
            .contentShape(Capsule().inset(by: min(0, (style.size.height - OnvoSize.touch) / 2)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled || isResting ? 1 : 0.42)
            .animation(OnvoMotion.control, value: configuration.isPressed)
            .animation(OnvoMotion.fade, value: style.isLoading)
            .allowsHitTesting(!style.isLoading)
            .accessibilityValue(style.isLoading ? tr("common.loading") : "")
    }

    /// Faded lemon leaves its label unreadable, so a lemon button that cannot be used yet is gray.
    private var isResting: Bool {
        guard !isEnabled, !style.isLoading else { return false }
        return switch style.kind {
        case .primary, .glassAction: true
        default: false
        }
    }

    /// One that floats stays on glass, or the page would show through its label.
    private var surface: OnvoButtonStyle.Kind {
        guard isResting else { return style.kind }
        return style.kind == .glassAction ? .glass : .secondary
    }

    private var foreground: Color {
        if isResting { return OnvoColor.textSecondary }
        return switch style.kind {
        case .primary, .glassAction: OnvoColor.onAction
        case .secondary, .plain, .glass, .onGlow: OnvoColor.text
        case .destructive: OnvoColor.danger
        case .inverse: OnvoColor.canvas
        case .white: OnvoColor.onAction
        }
    }
}

private struct OnvoButtonSurface: ViewModifier {
    let kind: OnvoButtonStyle.Kind
    let isPressed: Bool
    @Environment(\.isOnGlow) private var isOnGlow

    @ViewBuilder
    func body(content: Content) -> some View {
        switch kind {
        case .primary:
            content.background(isPressed ? OnvoColor.actionPressed : OnvoColor.action, in: Capsule())
        case .secondary:
            content.background(isPressed ? OnvoColor.fillPressed : OnvoColor.fill, in: Capsule())
        case .plain:
            content.opacity(isPressed ? 0.6 : 1)
        case .onGlow:
            content.background((isOnGlow ? OnvoColor.glowFill : OnvoColor.plainFill).opacity(isPressed ? 0.7 : 1), in: Capsule())
        case .destructive:
            content.background(OnvoColor.dangerSoft, in: Capsule())
        case .inverse:
            content.background(OnvoColor.text.opacity(isPressed ? 0.86 : 1), in: Capsule())
        case .white:
            content.background(.white.opacity(isPressed ? 0.8 : 1), in: Capsule())
        case .glass:
            content.glass(.regular, in: Capsule(), interactive: true)
        case .glassAction:
            content.glass(.action, in: Capsule(), interactive: true)
        }
    }
}

/// Cards, covers and rows that act as one button shrink a little when touched.
struct PressableButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(OnvoMotion.control, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}
