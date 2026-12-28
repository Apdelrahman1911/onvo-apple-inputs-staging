import SwiftUI

/// A post in a list, in a card of its own. A tap on its text or on free space opens the thread. Everything with an
/// action of its own keeps it.
struct PostCard: View {
    let post: Message
    let context: PostContext

    private var commands = PostCommands()
    @Environment(\.accessibilityVoiceOverEnabled) private var hasVoiceOver

    init(post: Message, context: PostContext) {
        self.post = post
        self.context = context
    }

    /// Between two cards, and between a card and the edge of the screen.
    static let margin = OnvoSpacing.feed
    /// Around everything in the card.
    static let inset: CGFloat = 14
    /// Between a face and the words beside it.
    static let gap: CGFloat = 10
    /// Words, media and buttons start on one line, beside the face, and end on one line.
    static let column = inset + PostFace.size + gap

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
                .padding(.top, 14)
                .padding(.bottom, OnvoSpacing.xs)
                .background(OnvoColor.card)
                .contentShape(Rectangle())
                .contentShape(.contextMenuPreview, RoundedRectangle.onvo(OnvoRadius.card))
                .onTapGesture { commands.open(post) }
                .contextMenu { PostMenuItems(post: post) }
            PostActions(post: post)
                .padding(.leading, Self.column)
                .padding(.trailing, Self.inset)
                .padding(.bottom, OnvoSpacing.xs)
                // The same actions are on the card itself, without four more stops on the way.
                .accessibilityHidden(hasVoiceOver)
        }
        .background(OnvoColor.card, in: RoundedRectangle.onvo(OnvoRadius.card))
        .clipShape(RoundedRectangle.onvo(OnvoRadius.card))
        .accessibilityElement(children: .contain)
        .postDesk()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            PostWords(post: post, size: .card) { commands.open(post) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(PostSpeech.words(post, likes: commands.count(.like, post), reposts: commands.count(.repost, post)))
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(tr("feed.a11y.openThread"))
                .accessibilityAction { commands.open(post) }
                .accessibilityActions { PostSpeechActions(post: post) }
                .padding(.horizontal, Self.inset)
            Group {
                PostMediaView(post: post)
                PostQuote(post: post)
            }
            .padding(.leading, Self.column)
            .padding(.trailing, Self.inset)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Everything a card says: why it is here, the question, and what the author wrote.
struct PostWords: View {
    enum Size {
        /// In a list, where long texts are cut.
        case card
        /// At the top of its thread, complete.
        case page
    }

    let post: Message
    let size: Size
    let onOpen: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    init(post: Message, size: Size, onOpen: @escaping () -> Void) {
        self.post = post
        self.size = size
        self.onOpen = onOpen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            if post.isComment, size == .card { ReplyContextLine(post: post) }
            if let person = post.repostedBy { RepostLine(person: person) }
            VStack(alignment: .leading, spacing: 0) {
                if size == .page {
                    page
                } else if let question = ThreadAdapter.questionMessage(from: post) {
                    PostQuestion(question: question) { menu }
                    author
                } else {
                    author
                }
            }
        }
    }

    private var menu: some View { PostMenuButton(post: post) }
    private static let pageFace: CGFloat = 44

    /// The one thing its thread is about: the author on top, and the words over the whole width in
    /// the size they were written in. The question it answers stands above it, with the line of a
    /// conversation from face to face, and not in a box like a quoted post.
    private var page: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            if let question = ThreadAdapter.questionMessage(from: post) {
                PostQuestion(question: question, face: Self.pageFace, gap: OnvoSpacing.md) { EmptyView() }
                    // The line ends right above the face it leads to.
                    .padding(.bottom, -OnvoSpacing.md)
            }
            HStack(spacing: OnvoSpacing.md) {
                PostFace(author: post.writer, size: Self.pageFace)
                // The exact time stands below the post.
                PostNameLine(author: post.writer, createdAt: "", isStacked: true)
            }
            if !post.isPublic, !post.isComment { AudienceLine(audience: post.audience) }
            if let text = post.body, !text.isEmpty {
                PostText(text: text, style: isShort(text) ? .title2 : .body, weight: .regular, isCut: false, onMore: onOpen)
            }
        }
    }

    /// Long texts read better at the normal size, and so does everything that is large already.
    private func isShort(_ text: String) -> Bool { text.utf16.count <= 280 && !textSize.isAccessibilitySize }

    private var author: some View {
        HStack(alignment: .top, spacing: PostCard.gap) {
            PostFace(author: post.writer)
            VStack(alignment: .leading, spacing: 4) {
                PostNameLine(author: post.writer, createdAt: post.createdAt) {
                    // The question above has the menu, as on the web.
                    if post.question == nil { menu }
                }
                if !post.isPublic, !post.isComment { AudienceLine(audience: post.audience) }
                if let text = post.body, !text.isEmpty {
                    PostText(text: text, style: .post, isCut: true, onMore: onOpen)
                }
            }
        }
    }
}

/// "Replying to @maya" and the start of what they said.
private struct ReplyContextLine: View {
    let post: Message

    var body: some View {
        HStack(spacing: 6) {
            Icon(.reply, size: 15, relativeTo: .footnote)
            Text(line).onvoFont(.meta, weight: .semibold).lineLimit(1).layoutPriority(1)
            if let text = post.replyTo?.body, !text.isEmpty {
                Text(verbatim: text).onvoFont(.meta).lineLimit(1).foregroundStyle(OnvoColor.textTertiary)
            }
        }
        .foregroundStyle(OnvoColor.textSecondary)
    }

    private var line: String {
        guard let parent = post.replyTo else { return tr("post.viewThread") }
        let name = parent.username.map { OnvoFormat.leftToRight("@" + $0) } ?? tr("compose.anon")
        return tr("feed.card.replyingTo", ["name": name])
    }
}

private struct RepostLine: View {
    let person: Author

    var body: some View {
        NavigationLink(value: Route.profile(person)) {
            HStack(spacing: 6) {
                Icon(.repost, size: 15, relativeTo: .footnote)
                Text(tr("post.repostedBy", ["name": person.name])).onvoFont(.meta, weight: .semibold).lineLimit(1)
            }
            .foregroundStyle(OnvoColor.textSecondary)
            .touchHeight(from: 20)
        }
        .buttonStyle(.pressable)
    }
}

/// Who else can see a post that is not for everybody.
struct AudienceLine: View {
    let audience: PostVisibility

    var body: some View {
        HStack(spacing: 5) {
            Icon(audience == .private ? .lock : .people, size: 14, relativeTo: .caption)
            Text(tr(audience == .private ? "compose.private" : "compose.followers")).onvoFont(.caption, weight: .semibold)
        }
        .foregroundStyle(OnvoColor.textSecondary)
        .accessibilityElement(children: .combine)
    }
}

/// The question a post answers. A line leads from its face to the face of the author.
private struct PostQuestion<Menu: View>: View {
    let question: Message
    var face = PostFace.size
    var gap = PostCard.gap
    @ViewBuilder let menu: () -> Menu

    var body: some View {
        HStack(alignment: .top, spacing: gap) {
            PostFace(author: question.writer, size: face)
            VStack(alignment: .leading, spacing: 4) {
                PostNameLine(author: question.writer, createdAt: question.createdAt, menu: menu)
                if let text = question.body, !text.isEmpty {
                    PostText(text: text, style: .post, isCut: false) {}
                }
                PostMediaView(post: question, isQuestion: true)
            }
            // Two people speak here, so there is clearly more air than between a name and its words.
            .padding(.bottom, 26)
        }
        .background(alignment: .topLeading) {
            Capsule()
                .fill(OnvoColor.hairline)
                .frame(width: 2)
                .padding(.top, face + 5)
                .padding(.bottom, 5)
                .padding(.leading, face / 2 - 1)
        }
    }
}
