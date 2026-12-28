import SwiftUI

/// The post inside a post, or the words for one that is gone.
struct PostQuote: View {
    let post: Message

    var body: some View {
        if let quote = post.quote {
            if let id = quote.postId {
                NavigationLink(value: Route.thread(postId: id)) { QuoteCard(quote: quote) }.buttonStyle(.pressable)
            } else {
                QuoteCard(quote: quote)
            }
        } else if post.quoteMessageId != nil {
            Text(tr("feed.card.unavailable"))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .quoteSurface()
        }
    }
}

private struct QuoteCard: View {
    let quote: Message.Quote

    var body: some View {
        let author = quote.isGuestAuthor ? Author.guest : quote.author ?? .guest
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if author.isGuest {
                    GuestAvatar(author: quote.author, size: 24)
                    Text(tr("guest.name")).onvoFont(.label).lineLimit(1)
                } else {
                    Avatar(url: author.avatarUrl, name: author.name, size: 24)
                    MemberName(author.name, badges: author.badgeMarks, style: .label).layoutPriority(1)
                    Text(verbatim: OnvoFormat.leftToRight("@\(author.username)"))
                        .onvoFont(.postMeta)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(OnvoColor.text)
            if let text = quote.body, !text.isEmpty {
                Text(verbatim: text)
                    .onvoFont(.postMeta)
                    .foregroundStyle(OnvoColor.text)
                    .lineLimit(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .autoDirection(text)
            } else {
                Text(tr("feed.card.viewPost")).onvoFont(.meta, weight: .semibold).foregroundStyle(OnvoColor.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .quoteSurface()
        .contentShape(RoundedRectangle.onvo(OnvoRadius.xl))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(PostSpeech.quote(quote))
    }
}

private extension View {
    func quoteSurface() -> some View {
        background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
    }
}
