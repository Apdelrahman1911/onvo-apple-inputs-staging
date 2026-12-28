import SwiftUI

extension PostVisibility {
    var icon: OnvoIcon {
        switch self {
        case .public: .globe
        case .followers: .people
        case .private: .lock
        }
    }

    @MainActor var title: String { tr("compose.\(rawValue)") }
    @MainActor var explanation: String { tr("feed.composer.audience.\(rawValue)") }
}

/// Who will see the post. It can not be changed later, so each choice says what it means.
struct AudienceMenu: View {
    @Binding var audience: PostVisibility

    var body: some View {
        Menu {
            Picker(tr("compose.visibility"), selection: $audience) {
                ForEach(PostVisibility.allCases) { option in
                    Label {
                        Text(option.title)
                        Text(option.explanation)
                    } icon: {
                        Image(onvo: option.icon)
                    }
                    .tag(option)
                }
            }
            .pickerStyle(.inline)
        } label: {
            MenuChip(title: audience.title, icon: audience.icon, surface: .glass)
        }
        .accessibilityLabel(tr("feed.a11y.audience", ["name": audience.title]))
        .accessibilityHint(audience.explanation)
        .sensoryFeedback(.selection, trigger: audience)
    }
}

/// What the post is about. Without a choice the server finds it out from the text.
struct TopicMenu: View {
    @Binding var topic: Category?

    var body: some View {
        Menu {
            Picker(tr("discover.topics"), selection: $topic) {
                Label(tr("compose.autoTopic"), onvo: .sparkles).tag(Category?.none)
                ForEach(Category.featured) { topic in
                    Label(topic.title, onvo: topic.icon).tag(Category?.some(topic))
                }
            }
            .pickerStyle(.inline)
        } label: {
            MenuChip(title: topic?.title ?? tr("discover.topics"), icon: topic?.icon ?? .hashtag, surface: .plain)
        }
        .accessibilityLabel(tr("discover.topics"))
        .accessibilityValue(topic?.title ?? tr("compose.autoTopic"))
        .sensoryFeedback(.selection, trigger: topic)
    }
}

/// Opens a menu: in glass above the keyboard, or as words in a line.
private struct MenuChip: View {
    enum Surface { case plain, glass }

    let title: String
    let icon: OnvoIcon
    let surface: Surface

    var body: some View {
        HStack(spacing: 5) {
            Icon(icon, size: 15, relativeTo: .footnote)
            Text(title).onvoLabelFont(.meta, weight: .semibold).lineLimit(1)
            Icon(.chevronDown, size: 12, relativeTo: .footnote).foregroundStyle(OnvoColor.textTertiary)
        }
        .foregroundStyle(surface == .glass ? OnvoColor.text : OnvoColor.textSecondary)
        .modifier(ChipSurface(surface: surface))
    }
}

private struct ChipSurface: ViewModifier {
    let surface: MenuChip.Surface

    func body(content: Content) -> some View {
        switch surface {
        case .plain: content.frame(minHeight: 28).touchHeight(from: 28)
        case .glass:
            content
                .padding(.horizontal, 14)
                .frame(minHeight: OnvoSize.touch)
                .glass(.regular, in: Capsule(), interactive: true)
        }
    }
}
