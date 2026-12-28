import CoreText
import SwiftUI
import UIKit
import os

/// The type scale. Sizes are for the default Dynamic Type setting and scale with it.
enum OnvoTextStyle: CaseIterable {
    case display, largeTitle, title, title2, headline, body, callout, label, meta, caption, number
    /// What people write in a list of posts, and the names above it. A large phone shows both a step larger.
    case post
    /// The handle and the time next to the name.
    case postMeta

    var size: CGFloat {
        switch self {
        case .display: 34
        case .largeTitle: 30
        case .title: 24
        case .title2: 20
        case .headline, .body: 17
        case .callout: 16
        case .label: 15
        case .meta: 14
        case .caption: 12.5
        case .number: 44
        case .post: OnvoSize.isLargeScreen ? 16 : 15
        case .postMeta: OnvoSize.isLargeScreen ? 15 : 14
        }
    }

    var weight: OnvoFont.Weight {
        switch self {
        case .display, .largeTitle, .title, .title2, .headline, .label, .number: .semibold
        case .body, .callout, .meta, .caption, .post, .postMeta: .regular
        }
    }

    var tracking: CGFloat {
        switch self {
        case .display: -0.8
        case .largeTitle: -0.6
        case .title: -0.4
        case .title2: -0.2
        case .number: -1
        default: 0
        }
    }

    var lineSpacing: CGFloat {
        switch self {
        case .body: 4
        case .callout, .post: 3
        case .meta: 2
        default: 0
        }
    }

    var relativeTo: Font.TextStyle {
        switch self {
        case .display, .largeTitle, .number: .largeTitle
        case .title: .title2
        case .title2: .title3
        case .headline: .headline
        case .body: .body
        case .callout, .post: .callout
        case .label, .postMeta: .subheadline
        case .meta: .footnote
        case .caption: .caption
        }
    }

    /// `relativeTo` for UIKit.
    fileprivate var metrics: UIFont.TextStyle {
        switch self {
        case .display, .largeTitle, .number: .largeTitle
        case .title: .title2
        case .title2: .title3
        case .headline: .headline
        case .body: .body
        case .callout, .post: .callout
        case .label, .postMeta: .subheadline
        case .meta: .footnote
        case .caption: .caption1
        }
    }
}

/// Gellix draws Latin text. It has no Arabic glyphs, so every font carries SF Arabic of
/// the same weight as its first fallback; the system would pick Geeza Pro otherwise. It has to be
/// SF Arabic itself: the system font has no Arabic either, and its own fallbacks are not followed.
/// Without the bundled files the whole app falls back to the system font.
enum OnvoFont {
    enum Weight: Int, CaseIterable {
        case regular, medium, semibold, bold, extrabold

        fileprivate var postScriptName: String {
            switch self {
            case .regular: "Gellix-Regular"
            case .medium: "Gellix-Medium"
            case .semibold: "Gellix-SemiBold"
            case .bold: "Gellix-Bold"
            case .extrabold: "Gellix-ExtraBold"
            }
        }

        fileprivate var system: UIFont.Weight {
            switch self {
            case .regular: .regular
            case .medium: .medium
            case .semibold: .semibold
            case .bold: .bold
            case .extrabold: .heavy
            }
        }

        /// How far below the middle of its line box a capital letter sits, in em.
        fileprivate var sink: CGFloat {
            switch self {
            case .regular: 0.066
            case .medium: 0.072
            case .semibold: 0.078
            case .bold: 0.087
            case .extrabold: 0.094
            }
        }

        /// One step heavier, for the system's Bold Text setting.
        fileprivate var emphasized: Weight { Weight(rawValue: rawValue + 1) ?? self }
    }

    private struct Key: Hashable {
        let weight: Weight
        let size: CGFloat
        let isSystem: Bool
    }

    private static let cache = OSAllocatedUnfairLock(uncheckedState: [Key: UIFont]())

    /// A font at an exact size. Prefer `onvoFont(_:)`, which knows the whole style.
    static func uiFont(_ weight: Weight, size: CGFloat) -> UIFont {
        let key = Key(weight: weight, size: (size * 4).rounded() / 4, isSystem: AppLocale.current.mixesFaces)
        return cache.withLockUnchecked { fonts in
            if let font = fonts[key] { return font }
            let font = make(key)
            fonts[key] = font
            return font
        }
    }

    /// For UIKit chrome that is configured once, such as navigation bar titles.
    static func fixed(_ style: OnvoTextStyle, weight: Weight? = nil) -> UIFont {
        let weight = weight ?? style.weight
        return uiFont(UITraitCollection.current.legibilityWeight == .bold ? weight.emphasized : weight, size: style.size)
    }

    /// A style as large as the text size asks for, where a view modifier can not be used.
    static func scaled(_ style: OnvoTextStyle, weight: Weight? = nil, at typeSize: DynamicTypeSize) -> Font {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
        let size = UIFontMetrics(forTextStyle: style.metrics).scaledValue(for: style.size, compatibleWith: traits)
        let base = fixed(style, weight: weight)
        return Font(base.withSize(size) as CTFont)
    }

    static func font(_ weight: Weight, size: CGFloat) -> Font {
        Font(uiFont(weight, size: size) as CTFont)
    }

    private static func make(_ key: Key) -> UIFont {
        let system = UIFont.systemFont(ofSize: key.size, weight: key.weight.system)
        guard !key.isSystem, let base = UIFont(name: key.weight.postScriptName, size: key.size) else { return system }
        let letter = "ا" as CFString
        let arabic = CTFontCreateForString(system as CTFont, letter, CFRange(location: 0, length: CFStringGetLength(letter)))
        let fallbacks = [CTFontCopyFontDescriptor(arabic) as UIFontDescriptor, system.fontDescriptor]
        let descriptor = base.fontDescriptor.addingAttributes([.cascadeList: fallbacks])
        return UIFont(descriptor: descriptor, size: key.size)
    }
}

extension View {
    /// Applies a style from the type scale: face, size, tracking and leading.
    func onvoFont(_ style: OnvoTextStyle, weight: OnvoFont.Weight? = nil) -> some View {
        modifier(OnvoFontModifier(style: style, weight: weight, centered: false))
    }

    /// The same for a single line inside a button, chip or badge. Gellix sits low in its
    /// line box, so the text is lifted until it looks centered. Layout does not change.
    /// - Parameter isAlone: false when another line stands below, which would then be too far away.
    func onvoLabelFont(_ style: OnvoTextStyle = .label, weight: OnvoFont.Weight? = nil, isAlone: Bool = true) -> some View {
        modifier(OnvoFontModifier(style: style, weight: weight, centered: isAlone))
    }

    /// The first letter of a name in the middle of a face or cover. It does not follow Dynamic Type.
    func onvoInitialFont(_ letter: String, size: CGFloat) -> some View {
        let isLatin = letter.unicodeScalars.allSatisfy { $0.value < 0x250 }
        return font(OnvoFont.font(.semibold, size: size)).offset(y: isLatin ? -size * OnvoFont.Weight.semibold.sink : 0)
    }
}

private struct OnvoFontModifier: ViewModifier {
    let style: OnvoTextStyle
    let weight: OnvoFont.Weight
    let centered: Bool
    @ScaledMetric private var scaledSize: CGFloat
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.locale) private var locale

    init(style: OnvoTextStyle, weight: OnvoFont.Weight?, centered: Bool) {
        self.style = style
        self.weight = weight ?? style.weight
        self.centered = centered
        _scaledSize = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        let language = AppLocale(rawValue: locale.identifier)
        // Letters that join are smaller at the same size, and spacing would break them.
        let size = language.isRTL ? scaledSize * (style.size + 1) / style.size : scaledSize
        let isOnvo = language.hasOnvoLetters
        let face = legibilityWeight == .bold ? weight.emphasized : weight
        content
            .font(OnvoFont.font(face, size: size))
            .tracking(isOnvo ? style.tracking : 0)
            .lineSpacing(style.lineSpacing)
            .offset(y: centered && isOnvo ? -size * face.sink : 0)
    }
}

/// `Text` with an ONVO face that can still be joined to other `Text` values.
extension Text {
    /// - Parameter typeSize: from the environment, which a `Text` alone can not read.
    func onvoFace(_ style: OnvoTextStyle, weight: OnvoFont.Weight? = nil, at typeSize: DynamicTypeSize) -> Text {
        font(OnvoFont.scaled(style, weight: weight, at: typeSize))
    }
}
