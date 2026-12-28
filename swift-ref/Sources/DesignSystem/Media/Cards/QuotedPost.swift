import SwiftUI

/// A post inside another one. A tap opens its thread.
struct QuotedPost: View {
    let quote: Message.Quote

    var body: some View {
        if let postId = quote.postId {
            NavigationLink(value: Route.thread(postId: postId)) { card }
                .buttonStyle(.pressable)
        } else {
            card
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if quote.isAnonymous {
                    GuestAvatar(author: quote.author, size: 22)
                } else {
                    Avatar(url: quote.author?.avatarUrl, name: quote.author?.name ?? "", size: 22)
                }
                if !quote.isAnonymous, let author = quote.author {
                    MemberName(author.name, badges: author.badgeMarks, style: .meta, weight: .semibold)
                    Text(verbatim: OnvoFormat.leftToRight("@\(author.username)"))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .lineLimit(1)
                } else {
                    Text(tr("guest.name")).onvoFont(.meta, weight: .semibold)
                }
            }
            if let text = quote.body, !text.isEmpty {
                Text(verbatim: text)
                    .onvoFont(.label, weight: .regular)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .lineLimit(4)
                    .autoDirection(text)
            }
        }
        .foregroundStyle(OnvoColor.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.md)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
        .contentShape(RoundedRectangle.onvo(OnvoRadius.xl))
        .accessibilityElement(children: .combine)
    }
}
