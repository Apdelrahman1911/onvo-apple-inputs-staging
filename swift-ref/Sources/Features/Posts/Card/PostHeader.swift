import SwiftUI

/// The face beside a post. It opens the profile, except for guests, who have none.
struct PostFace: View {
    static let size: CGFloat = 40

    let author: Author
    var size = PostFace.size

    var body: some View {
        if author.isGuest {
            GuestAvatar(author: author, size: size)
        } else {
            NavigationLink(value: Route.profile(author)) {
                Avatar(url: author.avatarUrl, name: author.name, size: size)
            }
            .buttonStyle(.pressable)
            // The person, and not the post around the face.
            .personMenu(author)
            .accessibilityLabel(tr("feed.a11y.profile", ["name": author.name]))
        }
    }
}

/// Name, seal, handle and time next to each other, and the menu alone at the end of the line. The handle
/// gives way first, the time and the menu never do. With large text, or on request, the handle stands below the name.
struct PostNameLine<Menu: View>: View {
    let author: Author
    /// Empty where the exact time stands somewhere else.
    let createdAt: String
    var isStacked = false
    @ViewBuilder let menu: () -> Menu
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                name.layoutPriority(1)
                if !hasTwoLines { handle }
                if !createdAt.isEmpty {
                    HStack(spacing: 5) {
                        Text(verbatim: "·").onvoFont(.postMeta).foregroundStyle(OnvoColor.textSecondary).accessibilityHidden(true)
                        PostTime(createdAt: createdAt)
                    }
                    .fixedSize()
                    .layoutPriority(2)
                }
                Spacer(minLength: OnvoSpacing.lg)
                menu().layoutPriority(2)
            }
            if hasTwoLines { handle }
        }
    }

    private var hasTwoLines: Bool { isStacked || textSize.isAccessibilitySize }

    @ViewBuilder
    private var name: some View {
        if author.isGuest {
            Text(tr("guest.name")).onvoFont(.post, weight: .semibold).foregroundStyle(OnvoColor.text).lineLimit(1)
        } else {
            NavigationLink(value: Route.profile(author)) {
                MemberName(author.name, badges: author.badgeMarks, style: .post, weight: .semibold).foregroundStyle(OnvoColor.text)
            }
            .buttonStyle(.pressable)
            .personMenu(author)
        }
    }

    @ViewBuilder
    private var handle: some View {
        if !author.isGuest {
            Text(verbatim: OnvoFormat.leftToRight("@\(author.username)"))
                .onvoFont(.postMeta)
                .foregroundStyle(OnvoColor.textSecondary)
                .lineLimit(1)
        }
    }
}

extension PostNameLine where Menu == EmptyView {
    init(author: Author, createdAt: String, isStacked: Bool = false) {
        self.init(author: author, createdAt: createdAt, isStacked: isStacked) { EmptyView() }
    }
}

/// How long ago something was posted. It moves on while it is on screen.
struct PostTime: View {
    let createdAt: String

    var body: some View {
        if let date = RelativeTime.date(from: createdAt) {
            TimelineView(.everyMinute) { _ in
                Text(verbatim: OnvoFormat.relative(date))
                    .onvoFont(.postMeta)
                    .monospacedDigit()
                    .foregroundStyle(OnvoColor.textSecondary)
                    .accessibilityLabel(OnvoFormat.spoken(date))
            }
        }
    }
}
