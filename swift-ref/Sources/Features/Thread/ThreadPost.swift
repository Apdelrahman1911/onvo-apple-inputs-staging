import SwiftUI

/// The post at the top of its thread: complete, with the exact time, and the numbers in words above the actions.
/// Its menu is in the bar.
struct ThreadPost: View {
    let thread: Thread
    let onReply: () -> Void
    private var commands = PostCommands()

    init(thread: Thread, onReply: @escaping () -> Void) {
        self.thread = thread
        self.onReply = onReply
    }

    private var post: Message { thread.answer }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PostWords(post: post, size: .page) {}
                .textSelection(.enabled)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(PostSpeech.words(post, likes: likes, reposts: reposts))
                .accessibilityActions { PostSpeechActions(post: post, onReply: onReply) }
            PostMediaView(post: post, isPage: true)
            PostQuote(post: post)
            if let date = RelativeTime.date(from: post.createdAt) {
                Text(verbatim: OnvoFormat.dateTime(date))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
            }
            VStack(spacing: 4) {
                Hairline()
                if likes + reposts > 0 {
                    numbers
                    Hairline()
                }
                PostPageActions(post: post, onReply: onReply)
                Hairline()
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
        .padding(.top, OnvoSpacing.md)
    }

    private var likes: Int { commands.count(.like, post) }
    private var reposts: Int { post.canRepost ? commands.count(.repost, post) : 0 }

    private var numbers: some View {
        FlowLayout(spacing: OnvoSpacing.lg, lineSpacing: 0) {
            if reposts > 0 { number(reposts, "post.repostsLabel", .reposts) }
            if likes > 0 { number(likes, "post.likesLabel", .likes) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func number(_ count: Int, _ label: String, _ tab: InteractionsRequest.Tab) -> some View {
        Button { commands.showReactions(post, first: tab) } label: {
            HStack(spacing: 4) {
                Text(verbatim: OnvoFormat.compact(count))
                    .onvoFont(.meta, weight: .bold)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(count)))
                    .foregroundStyle(OnvoColor.text)
                Text(tr(label)).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .frame(minHeight: 36)
            .touchHeight(from: 36)
        }
        .buttonStyle(.pressable)
        .onvoAnimation(OnvoMotion.control, value: count)
        .accessibilityLabel("\(OnvoFormat.grouped(count)) \(tr(label))")
    }
}
