import SwiftUI

/// The shape of a conversation while it loads.
struct ChatSkeleton: View {
    private static let widths: [(isMine: Bool, width: CGFloat)] = [
        (false, 210), (false, 150), (true, 180), (false, 240), (true, 120), (true, 220), (false, 170),
    ]

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            Spacer(minLength: 0)
            ForEach(Self.widths.indices, id: \.self) { index in
                let row = Self.widths[index]
                SkeletonBox(radius: OnvoRadius.bubble)
                    .frame(width: row.width, height: 40)
                    .frame(maxWidth: .infinity, alignment: row.isMine ? .trailing : .leading)
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.vertical, OnvoSpacing.lg)
        .readableWidth(ChatLayout.column)
        .skeleton()
    }
}

/// The start of a chat: who it is with, and who can read it.
struct ChatIntro: View {
    let chat: ChatModel

    var body: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if let person = chat.person {
                Avatar(url: person.avatarUrl, name: person.name, size: 84)
                MemberName(person.name, badges: person.badgeMarks, style: .title2, wraps: true)
            } else if let group = chat.group {
                AvatarStack(group.members, max: 4, size: 52)
                Text(verbatim: group.name).onvoFont(.title2)
            }
            HStack(spacing: 5) {
                Icon(.lock, size: 15)
                Text(tr(chat.isDirect ? "inbox.chat.private" : "inbox.group.private")).onvoFont(.meta)
            }
            .foregroundStyle(OnvoColor.textSecondary)
            if chat.isEmpty {
                Text(tr(chat.isDirect ? "inbox.chat.startDirect" : "inbox.chat.startGroup"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .padding(.top, OnvoSpacing.xs)
            }
        }
        .foregroundStyle(OnvoColor.text)
        .multilineTextAlignment(.center)
        .padding(.horizontal, OnvoSpacing.xl)
        .padding(.vertical, OnvoSpacing.xl)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// What stands in the place of the composer when nobody can write here.
struct ChatLockBar: View {
    let lock: ChatLock
    let person: Author?
    let onAdd: () -> Void
    @Environment(AppRouter.self) private var router
    private var people = PeopleActions()

    init(lock: ChatLock, person: Author?, onAdd: @escaping () -> Void) {
        self.lock = lock
        self.person = person
        self.onAdd = onAdd
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: OnvoSpacing.sm) {
                Icon(.lock, size: 17).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                Text(text).onvoFont(.meta).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(OnvoColor.textSecondary)
            .multilineTextAlignment(.leading)
            action
        }
        .padding(OnvoSpacing.lg)
        .frame(maxWidth: .infinity)
        .glass(in: RoundedRectangle.onvo(OnvoRadius.card))
    }

    private var text: String {
        switch lock {
        case .alone: tr("inbox.chat.lockedGroup")
        case .blocked: tr("inbox.chat.lockedBlocked")
        case .mustFollow: tr("inbox.chat.lockedFollow")
        case .mustBeFollowed: tr("inbox.chat.lockedFollowing")
        case .closed: tr("inbox.chat.lockedOther")
        }
    }

    @ViewBuilder
    private var action: some View {
        switch lock {
        case .alone(canAdd: true):
            OnvoButton(tr("inbox.group.add"), icon: .personPlus, kind: .secondary, action: onAdd)
        case .blocked:
            if let person { OnvoButton(tr("profile.unblock"), kind: .secondary, task: { await people.setBlocked(false, person) }) }
        case .mustFollow:
            if let person {
                OnvoButton(OnvoFormat.leftToRight("@\(person.username)"), kind: .secondary) { router.open(.profile(person)) }
            }
        case .alone, .mustBeFollowed, .closed: EmptyView()
        }
    }
}

/// How wide a conversation gets.
enum ChatLayout {
    static let column: CGFloat = 760
    /// The free side of a bubble, together with the margins of the page.
    static let free: CGFloat = 64
    static let bubble: CGFloat = 500
    static let face: CGFloat = 32
    static let run: CGFloat = 3
    static let gap: CGFloat = 14
    /// Closer to the end than this counts as reading the newest message.
    static let end: CGFloat = 36
}
