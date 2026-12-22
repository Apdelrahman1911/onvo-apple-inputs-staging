import SwiftUI

/// Per-string writing direction for USER-GENERATED text. An Arabic post inside an
/// English UI (or vice-versa) should follow its OWN script — right-aligned + RTL
/// base direction for Arabic/Hebrew, left for everything else — without flipping
/// the surrounding chrome. Mirrors the web's `dir="auto"`.
enum TextDirection {
    /// RTL if the first STRONG directional character belongs to an RTL script.
    static func isRTL(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            switch scalar.value {
            // Hebrew, Arabic, Syriac, Thaana, NKo, Arabic Supplement/Extended,
            // Arabic Presentation Forms — the strong-RTL blocks.
            case 0x0590...0x05FF, 0x0600...0x06FF, 0x0700...0x074F, 0x0750...0x077F,
                 0x0780...0x07BF, 0x07C0...0x08FF, 0xFB1D...0xFB4F, 0xFB50...0xFDFF, 0xFE70...0xFEFF:
                return true
            // Strong-LTR: Latin, Greek, Cyrillic, etc.
            case 0x0041...0x005A, 0x0061...0x007A, 0x00C0...0x02AF, 0x0370...0x03FF, 0x0400...0x04FF:
                return false
            default:
                continue // neutral (digits, punctuation, emoji, whitespace) → keep scanning
            }
        }
        return false
    }
}

extension View {
    /// Lay this text out following `text`'s own script. Apply to the `Text` (its
    /// `.frame(alignment: .leading)` resolves to the correct side because we set
    /// the layout direction here too).
    ///
    /// Alignment is always `.leading`: `TextAlignment` is resolved *relative to*
    /// the layout direction, so once we set RTL here, `.leading` already lands on
    /// the right edge. Using `.trailing` would double-flip and push RTL text to
    /// the LEFT.
    func autoDirection(_ text: String?) -> some View {
        let rtl = TextDirection.isRTL(text ?? "")
        return self
            .multilineTextAlignment(.leading)
            .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    }
}
