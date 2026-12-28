import SwiftUI

/// A question as one card: who and when on top, the words and what came with them below, all on
/// the same edge.
struct QuestionCard<Header: View, Content: View>: View {
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            header
            content
        }
        .padding(OnvoSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

/// Who asked, and when.
struct SenderLine: View {
    let question: Message
    /// Beside a received question: nobody else can read it.
    var isPrivate = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let author = question.author, !question.isAnonymous {
                MemberName(author.name, badges: author.badgeMarks, style: .headline, weight: .semibold).foregroundStyle(OnvoColor.text)
            } else {
                Text(verbatim: isPrivate ? question.inboxName(tr("inbox.row.anonymous")) : tr("inbox.question.anonymous"))
                    .onvoFont(.headline).foregroundStyle(OnvoColor.text)
            }
            HStack(spacing: 5) {
                Text(verbatim: QuestionTime.short(question))
                if isPrivate {
                    Text(verbatim: "·")
                    Icon(.lock, filled: true, size: 13)
                    Text(tr("inbox.question.onlyYou"))
                }
            }
            .onvoFont(.meta)
            .foregroundStyle(OnvoColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

@MainActor
enum QuestionTime {
    static func short(_ question: Message) -> String {
        RelativeTime.date(from: question.createdAt).map { OnvoFormat.relative($0) } ?? ""
    }

    static func spoken(_ question: Message) -> String {
        RelativeTime.date(from: question.createdAt).map { OnvoFormat.spoken($0) } ?? ""
    }
}

/// The photo, the film, the song or the game of a question.
struct QuestionMedia: View {
    let question: Message
    var maxHeight: CGFloat = 360

    var body: some View {
        if let game = question.game {
            GameShareCard(ref: game, source: nil, size: .post)
        } else if question.mediaUrl != nil || question.attachment != nil {
            MediaEmbed(url: question.mediaUrl ?? "", type: question.mediaType, maxHeight: maxHeight, media: question.media)
        }
    }
}

/// The words of a question, the largest text of its card. Long ones step back to reading size.
struct QuestionText: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .onvoFont(text.count < 160 ? .title2 : .headline, weight: text.count < 320 ? .semibold : .regular)
            .foregroundStyle(OnvoColor.text)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .autoDirection(text)
    }
}
