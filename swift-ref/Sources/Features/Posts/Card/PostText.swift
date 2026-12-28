import SwiftUI

/// What somebody wrote, as they wrote it. Direction and alignment follow the text and not the
/// language of the app. Web addresses are links; those of ONVO stay in the app.
struct PostText: View {
    let text: String
    let style: OnvoTextStyle
    var weight: OnvoFont.Weight?
    /// Whom an answer is for, before the words.
    var mention: String?
    /// Long texts end after twelve lines with a way to the rest.
    let isCut: Bool
    let onMore: () -> Void

    private static let lines = 12
    @State private var fullHeight: CGFloat = 0
    @State private var shownHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            words
                .lineLimit(isCut ? Self.lines : nil)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { if isCut, mayBeLong { ruler } }
                .autoDirection(text)
            if isCut, hasMore {
                Button(tr("feed.card.showMore"), action: onMore)
                    .buttonStyle(.pressable)
                    .onvoLabelFont(.meta, weight: .semibold)
                    .foregroundStyle(OnvoColor.accent)
                    .touchHeight(from: 24)
            }
        }
    }

    private var words: some View {
        (name + Text(PostLinks.text(text)).foregroundStyle(OnvoColor.text)).onvoFont(style, weight: weight).tint(OnvoColor.accent)
    }

    private var name: Text {
        guard let mention, !text.lowercased().hasPrefix("@" + mention.lowercased()) else { return Text(verbatim: "") }
        return Text(verbatim: OnvoFormat.leftToRight("@" + mention) + " ").foregroundStyle(OnvoColor.accent)
    }

    /// The whole text at the same width, to know whether something is missing.
    private var ruler: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { shownHeight = $0 }
            words
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
                .hidden()
                .accessibilityHidden(true)
        }
        // The full text must not make the row any taller.
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var hasMore: Bool {
        guard fullHeight > 0, shownHeight > 0 else { return isSurelyLong }
        return fullHeight > shownHeight + 2
    }

    /// Short texts are most of a feed, and measuring them twice is wasted.
    private var mayBeLong: Bool { text.utf16.count > 220 || breaks >= Self.lines }
    /// The first guess, so that the line does not appear after the row did.
    private var isSurelyLong: Bool { text.utf16.count > 900 || breaks >= Self.lines }
    private var breaks: Int { text.utf8.reduce(0) { $0 + ($1 == 10 ? 1 : 0) } }
}

/// Finds the web addresses in a text once.
private enum PostLinks {
    private final class Box {
        let text: AttributedString
        init(_ text: AttributedString) { self.text = text }
    }

    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 300
        return cache
    }()
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    static func text(_ plain: String) -> AttributedString {
        // Without a dot there is no address.
        guard plain.utf8.contains(0x2E) else { return AttributedString(plain) }
        if let known = cache.object(forKey: plain as NSString) { return known.text }
        var text = AttributedString(plain)
        for match in detector?.matches(in: plain, range: NSRange(plain.startIndex..., in: plain)) ?? [] {
            guard let url = match.url, ["https", "http"].contains(url.scheme?.lowercased()),
                  let range = Range(match.range, in: plain),
                  let start = AttributedString.Index(range.lowerBound, within: text),
                  let end = AttributedString.Index(range.upperBound, within: text) else { continue }
            text[start..<end].link = url
            text[start..<end].underlineStyle = .single
        }
        cache.setObject(Box(text), forKey: plain as NSString)
        return text
    }
}
