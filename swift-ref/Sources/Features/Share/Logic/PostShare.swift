import Foundation

/// Port of the web's `lib/share.ts` `generatePostShare` — builds the shareable
/// TEXT for a post: a single `question → answer` line (`←` when the question
/// starts with Arabic), capped to a tweet minus the URL, truncating each half
/// with `...`. With no question (an originated post) the arrow is dropped and
/// only the answer is used.
enum PostShare {
    static func text(question: String?, answer: String?, urlLength: Int = 24) -> String {
        let ftxt = (question ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let stxt = (answer ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let firstScalar = (ftxt.split(separator: " ").first.map(String.init) ?? "").unicodeScalars.first
        let isArabic = firstScalar.map { $0.value >= 0x0600 && $0.value <= 0x06FF } ?? false
        let symb = isArabic ? "←" : "→"
        let cof = ftxt.count, cos = stxt.count
        let maxnum = max(40, 280 - urlLength - 4)
        let hfnum = maxnum / 2

        func head(_ s: String, _ n: Int) -> String { String(s.prefix(max(0, n))) }

        var text: String
        if cof + cos > maxnum {
            if cof > hfnum && cos > hfnum {
                text = "\(head(ftxt, hfnum - 3))... \(symb) \(head(stxt, hfnum - 3))..."
            } else if cof > hfnum {
                let bl = cof > maxnum - cos ? "..." : ""
                text = "\(head(ftxt, 2 * hfnum - cos - bl.count))\(bl) \(symb) \(stxt)"
            } else {
                let bl = cos > maxnum - cof ? "..." : ""
                text = "\(ftxt) \(symb) \(head(stxt, 2 * hfnum - cof - bl.count))\(bl)"
            }
        } else {
            text = "\(ftxt) \(symb) \(stxt)"
        }
        if ftxt.isEmpty { text = text.replacingOccurrences(of: symb, with: "") }
        return text.trimmingCharacters(in: .whitespaces)
    }
}
