import SwiftUI

/// The heading of a page section.
///
///     SectionHeader(tr("games.topRated"), actionTitle: tr("common.seeAll")) { … }
///     SectionHeader(tr("rooms.title"), count: 3) { OnvoButton(…) }
struct SectionHeader<Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let count: Int?
    private let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: String, subtitle: String? = nil, count: Int? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.count = count
        self.trailing = trailing()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.sm))
            : AnyLayout(HStackLayout(alignment: .center, spacing: OnvoSpacing.md))
        layout {
            heading.frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title).onvoFont(.title2).foregroundStyle(OnvoColor.text)
                if let count {
                    Text(verbatim: "\(count)")
                        .onvoFont(.callout)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(count)))
                        .foregroundStyle(OnvoColor.textTertiary)
                }
            }
            if let subtitle {
                Text(subtitle).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, count: Int? = nil) {
        self.init(title, subtitle: subtitle, count: count) { EmptyView() }
    }
}

extension SectionHeader where Trailing == SectionHeaderLink {
    /// - Parameter actionTitle: such as "See all". VoiceOver adds the section's own title.
    init(_ title: String, subtitle: String? = nil, count: Int? = nil, actionTitle: String,
         action: @escaping () -> Void) {
        self.init(title, subtitle: subtitle, count: count) {
            SectionHeaderLink(title: actionTitle, section: title, action: action)
        }
    }
}

struct SectionHeaderLink: View {
    let title: String
    let section: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text(title).onvoLabelFont(.meta, weight: .semibold)
                Icon(.chevronRight, size: 15)
            }
            .foregroundStyle(OnvoColor.textSecondary)
            .frame(minHeight: 28)
            .touchHeight(from: 28)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel(Text(verbatim: "\(title), \(section)"))
    }
}
