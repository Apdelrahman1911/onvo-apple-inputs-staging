import SwiftUI

/// A titled card of rows for settings and forms.
///
///     GroupedSection(tr("settings.account"), footer: tr("settings.account.note")) {
///         NavigationLink(value: route) { OnvoRow(tr("settings.sessions"), icon: .devices, accessory: .chevron) }
///             .buttonStyle(.row)
///         ToggleRow(tr("settings.private"), icon: .lock, isOn: $isPrivate)
///     }
struct GroupedSection<Content: View>: View {
    private let title: String?
    private let footer: String?
    private let isRaised: Bool
    private let content: Content

    /// - Parameter isRaised: for sections on a sheet.
    init(_ title: String? = nil, footer: String? = nil, isRaised: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.isRaised = isRaised
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            VStack(alignment: .leading, spacing: 0) {
                if let title {
                    Text(title)
                        .onvoFont(.headline)
                        .foregroundStyle(OnvoColor.text)
                        .padding(.horizontal, OnvoSpacing.lg)
                        .padding(.top, OnvoSpacing.md)
                        .padding(.bottom, OnvoSpacing.xs)
                        .accessibilityAddTraits(.isHeader)
                }
                content
            }
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(isRaised: isRaised)
            if let footer {
                Text(footer)
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .padding(.horizontal, OnvoSpacing.lg)
            }
        }
    }
}

/// The mark at the end of a row that says what a tap does.
enum RowAccessory {
    case none
    /// Opens another page in the app.
    case chevron
    /// Leaves the app.
    case external
    /// The chosen row of a list.
    case check
    case loading
}

/// The content of one row: icon, title, a line of detail, a value and an ending.
/// Wrap it in a `NavigationLink` with `.buttonStyle(.row)`, or use `ActionRow` and `ToggleRow`.
struct OnvoRow<Trailing: View>: View {
    private let title: String
    private let detail: String?
    private let icon: OnvoIcon?
    private let value: String?
    private let badge: Int
    private let isDestructive: Bool
    private let accessory: RowAccessory
    private let trailing: Trailing
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter trailing: a custom view between the value and the accessory.
    init(_ title: String, detail: String? = nil, icon: OnvoIcon? = nil, value: String? = nil, badge: Int = 0,
         isDestructive: Bool = false, accessory: RowAccessory = .none, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.detail = detail
        self.icon = icon
        self.value = value
        self.badge = badge
        self.isDestructive = isDestructive
        self.accessory = accessory
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            if let icon {
                Icon(icon, size: 22)
                    .foregroundStyle(isDestructive ? OnvoColor.danger : OnvoColor.text)
                    .frame(minWidth: 26)
                    .accessibilityHidden(true)
            }
            texts.frame(maxWidth: .infinity, alignment: .leading)
            if badge > 0 {
                // The badge is silent by itself, because buttons announce theirs as a value.
                CountBadge(badge)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(badge)"))
            }
            trailing
            ending
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .padding(.vertical, 10)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .opacity(isEnabled ? 1 : 0.42)
    }

    /// The value moves below the title when large text leaves no room beside it.
    private var texts: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .onvoLabelFont(.callout, isAlone: detail == nil)
                    .foregroundStyle(isDestructive ? OnvoColor.danger : OnvoColor.text)
                if let detail {
                    Text(detail).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value {
                Text(value)
                    .onvoLabelFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                    .truncationMode(.middle)
            }
        }
    }

    @ViewBuilder
    private var ending: some View {
        switch accessory {
        case .none: EmptyView()
        case .chevron: Icon(.chevronRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
        case .external: Icon(.arrowUpRight, size: 18).foregroundStyle(OnvoColor.textTertiary)
        case .check: Icon(.check, size: 20).foregroundStyle(OnvoColor.accent)
        case .loading: ProgressView().controlSize(.small)
        }
    }
}

extension OnvoRow where Trailing == EmptyView {
    init(_ title: String, detail: String? = nil, icon: OnvoIcon? = nil, value: String? = nil, badge: Int = 0,
         isDestructive: Bool = false, accessory: RowAccessory = .none) {
        self.init(title, detail: detail, icon: icon, value: value, badge: badge, isDestructive: isDestructive,
                  accessory: accessory) { EmptyView() }
    }
}

/// A row that does something when tapped.
struct ActionRow: View {
    private let row: OnvoRow<EmptyView>
    private let isSelected: Bool
    private let isLoading: Bool
    private let action: () -> Void

    /// - Parameter isLoading: shows a spinner in place of the accessory and ignores taps.
    init(_ title: String, detail: String? = nil, icon: OnvoIcon? = nil, value: String? = nil, badge: Int = 0,
         isDestructive: Bool = false, accessory: RowAccessory = .none, isLoading: Bool = false,
         action: @escaping () -> Void) {
        row = OnvoRow(title, detail: detail, icon: icon, value: value, badge: badge, isDestructive: isDestructive,
                      accessory: isLoading ? .loading : accessory)
        if case .check = accessory { isSelected = true } else { isSelected = false }
        self.isLoading = isLoading
        self.action = action
    }

    var body: some View {
        Button(action: action) { row }
            .buttonStyle(.row)
            .allowsHitTesting(!isLoading)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A row with a switch. The whole row can be tapped.
struct ToggleRow: View {
    private let title: String
    private let detail: String?
    private let icon: OnvoIcon?
    @Binding private var isOn: Bool

    init(_ title: String, detail: String? = nil, icon: OnvoIcon? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        self.icon = icon
        _isOn = isOn
    }

    var body: some View {
        // The style lays out label and switch, the row brings the icon and the texts.
        Toggle(isOn: $isOn) { OnvoRow(title, detail: detail, icon: icon) }
            .toggleStyle(.onvoRow)
    }
}

/// Highlights the full width of a row while it is pressed.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? OnvoColor.fill : .clear)
            .animation(OnvoMotion.fade, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}

/// A quiet remark inside a page or form, with an optional way to act on it.
struct InfoNote: View {
    enum Tone { case neutral, highlight, warning, danger }

    private let text: String
    private let icon: OnvoIcon?
    private let tone: Tone
    private let actionTitle: String?
    private let action: () -> Void

    init(_ text: String, icon: OnvoIcon? = .info, tone: Tone = .neutral, actionTitle: String? = nil,
         action: @escaping () -> Void = {}) {
        self.text = text
        self.icon = icon
        self.tone = tone
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if let icon { Icon(icon, size: 19).foregroundStyle(iconColor).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                Text(text)
                    .onvoFont(.meta)
                    .foregroundStyle(tone == .neutral ? OnvoColor.textSecondary : OnvoColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle {
                    OnvoButton(actionTitle, kind: .inverse, size: .small, action: action)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(surface, in: RoundedRectangle.onvo(OnvoRadius.xl))
        .speaks(tone == .danger ? text : nil)
    }

    private var iconColor: Color {
        switch tone {
        case .neutral: OnvoColor.textSecondary
        case .highlight: OnvoColor.accent
        case .warning: OnvoColor.warning
        case .danger: OnvoColor.danger
        }
    }

    private var surface: Color {
        switch tone {
        case .neutral: OnvoColor.fill
        case .highlight: OnvoColor.accentSoft
        case .warning: OnvoColor.warning.opacity(0.12)
        case .danger: OnvoColor.dangerSoft
        }
    }
}
