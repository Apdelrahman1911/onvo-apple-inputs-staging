import SwiftUI

/// The words of a message, with people and ONVO addresses as links.
struct MessageText: View {
    let text: String
    let message: ChatMessage
    let isMine: Bool
    let present: Set<String>
    let viewer: String?
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.chatLook) private var look

    /// Links to people stay inside the chat. No other text can make one.
    static let scheme = "onvo-person"

    var body: some View {
        Text(words)
            // On a colored bubble the regular weight looks thinner than the same words on the page.
            .onvoFont(.callout, weight: .medium)
            .foregroundStyle(isMine ? look.onMine : OnvoColor.text)
            .tint(isMine ? look.onMine : look.accent)
            .fixedSize(horizontal: false, vertical: true)
            .autoDirection(text)
    }

    private var words: AttributedString {
        var words = AttributedString(text)
        if let address = ChatText.address(text) {
            words.link = address
            words.underlineStyle = .single
            return words
        }
        for mention in ChatText.mentions(in: text, tagged: message.mentions, present: present) {
            guard let start = AttributedString.Index(mention.range.lowerBound, within: words),
                  let end = AttributedString.Index(mention.range.upperBound, within: words) else { continue }
            words[start..<end].link = URL(string: "\(Self.scheme):\(mention.person.id)")
            if mention.person.id == viewer {
                words[start..<end].font = OnvoFont.scaled(.callout, weight: .bold, at: textSize)
            } else {
                words[start..<end].underlineStyle = .single
            }
        }
        return words
    }
}

/// The message this one answers.
struct QuoteLine: View {
    let quote: ChatQuote
    let name: String
    let isMine: Bool
    @Environment(\.chatLook) private var look

    var body: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.sm) {
            Capsule().frame(width: 2)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).onvoFont(.caption, weight: .semibold).lineLimit(1)
                Text(verbatim: quote.preview)
                    .onvoFont(.meta)
                    .lineLimit(2)
                    .autoDirection(quote.preview)
            }
        }
        .foregroundStyle(isMine ? look.onMineSecondary : OnvoColor.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .contentShape(Rectangle())
    }
}

extension ChatQuote {
    @MainActor var preview: String {
        if let body, body.contains(where: { !$0.isWhitespace }) { return body }
        return title ?? tr("dm.attachment")
    }
}
