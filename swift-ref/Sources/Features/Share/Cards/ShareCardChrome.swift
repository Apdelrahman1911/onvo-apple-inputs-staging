import SwiftUI
import UIKit

extension OnvoColor {
    /// Fixed tones of the pictures: they look the same whatever theme the phone of their author uses.
    enum CardTone {
        static let night = Color(hex: 0x0F0F0F)
        static let raised = Color(hex: 0x1C1C1C)
        static let paper = Color(hex: 0xF5F6F2)
        static let lemonShade = Color(hex: 0xB3EE47)
    }
}

/// The colors of the words on a picture.
struct CardInk {
    let text: Color
    let quiet: Color
    /// Fills the button and the seals, with `onAccent` on top.
    let accent: Color
    let onAccent: Color
    /// Behind a question and other small parts.
    let fill: Color

    static let onDark = CardInk(text: .white, quiet: .white.opacity(0.74), accent: OnvoColor.lemon, onAccent: OnvoColor.onAction, fill: .white.opacity(0.14))
    static let onLight = CardInk(text: OnvoColor.onAction, quiet: Color(hex: 0x5C6356), accent: OnvoColor.onAction, onAccent: OnvoColor.lemon,
                                 fill: Color(hex: 0x2A3415, alpha: 0.07))
    static let onLemon = CardInk(text: OnvoColor.onAction, quiet: OnvoColor.onAction.opacity(0.7), accent: OnvoColor.onAction,
                                 onAccent: OnvoColor.lemon, fill: OnvoColor.onAction.opacity(0.1))
}

extension Text {
    /// Pictures do not follow the text size of the phone.
    func cardFont(_ weight: OnvoFont.Weight, _ size: CGFloat) -> Text { font(OnvoFont.font(weight, size: size)) }
}

/// Words as large as their length allows.
struct CardWords: View {
    let text: String
    let color: Color
    /// For a few words, and for a long text.
    var sizes: (few: CGFloat, many: CGFloat) = (40, 20)
    var weight = OnvoFont.Weight.semibold
    var lines = 9
    var alignment = TextAlignment.leading

    var body: some View {
        let size = Self.size(of: text, sizes)
        Text(verbatim: text).cardFont(weight, size)
            .tracking(TextDirection.isRTL(text) ? 0 : -size * 0.02)
            .lineSpacing(size * 0.08)
            .foregroundStyle(color)
            .multilineTextAlignment(alignment)
            .lineLimit(lines)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func size(of text: String, _ sizes: (few: CGFloat, many: CGFloat)) -> CGFloat {
        let share = min(max(Double(text.count - 14) / 220, 0), 1)
        return (sizes.few - (sizes.few - sizes.many) * pow(share, 0.5)).rounded()
    }
}

/// A picture that fills whatever space it is given.
struct CardFill: View {
    let picture: UIImage

    var body: some View {
        Color.clear.overlay { Image(uiImage: picture).resizable().interpolation(.high).scaledToFill() }.clipped()
    }
}

/// The art of a card with round corners. Its shape follows the picture as far as the room allows.
struct CardArt: View {
    let picture: UIImage
    var ratio: CGFloat?
    var radius: CGFloat = 20

    private var own: CGFloat { min(max(picture.size.width / max(picture.size.height, 1), 0.9), 16 / 9) }

    var body: some View {
        CardFill(picture: picture)
            .aspectRatio(ratio ?? own, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.7) }
    }
}

struct CardLogo: View {
    let color: Color
    var height: CGFloat = 26

    var body: some View {
        Image("OnvoWordmark").renderingMode(.template).resizable().scaledToFit()
            .frame(height: height)
            .foregroundStyle(color)
    }
}

/// Where the piece is from: the name of ONVO and the address that people can type.
struct CardSign: View {
    let data: ShareCardData
    let ink: CardInk

    var body: some View {
        HStack(spacing: 10) {
            CardLogo(color: ink.text)
            Text(verbatim: data.address).cardFont(.medium, 14).foregroundStyle(ink.quiet).lineLimit(1)
        }
    }
}

/// The photo of the author, or the first letter on the accent color.
struct CardAvatar: View {
    let data: ShareCardData
    let ink: CardInk
    let size: CGFloat
    var ring: CGFloat = 0

    var body: some View {
        Group {
            if let picture = data.avatar {
                CardFill(picture: picture)
            } else {
                Text(verbatim: data.initial).cardFont(.semibold, size * 0.42)
                    .foregroundStyle(ink.onAccent)
                    .frame(width: size, height: size)
                    .background(ink.accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(AvatarShape(isSquare: data.isBusiness))
        .overlay { if ring > 0 { AvatarShape(isSquare: data.isBusiness).strokeBorder(.white, lineWidth: ring) } }
    }
}

struct CardGuestAvatar: View {
    let data: ShareCardData
    var size: CGFloat = 30

    var body: some View {
        Group {
            if let picture = data.guestAvatar {
                CardFill(picture: picture)
            } else {
                // Only until the picture of the server is there.
                Image(onvo: .person, filled: true).resizable().scaledToFit()
                    .foregroundStyle(Color(hex: 0x5C6356))
                    .frame(width: size * 0.58, height: size * 0.58)
                    .frame(width: size, height: size)
                    .background(Color(hex: 0xE3E7DC))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// The name with its seals.
struct CardName: View {
    let data: ShareCardData
    let ink: CardInk
    let size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.24) {
            Text(verbatim: data.name).cardFont(.semibold, size).foregroundStyle(ink.text).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 2) {
                ForEach(data.marks, id: \.self) { seal($0) }
            }
            .fixedSize()
        }
    }

    private func seal(_ mark: BadgeMark) -> some View {
        ZStack {
            ForEach(Array(BadgeShape.layers(of: mark.artwork).enumerated()), id: \.offset) { index, shape in
                shape.fill(index == 1 ? ink.onAccent : ink.accent, style: FillStyle(eoFill: true))
            }
        }
        .frame(width: size * 0.86, height: size * 0.86)
    }
}

/// Face, name and handle in one line. A question belongs to somebody without a name, not to the person who got it.
struct CardByline: View {
    let data: ShareCardData
    let ink: CardInk
    var size: CGFloat = 42

    var body: some View {
        HStack(spacing: size * 0.26) {
            if data.kind == .question {
                CardGuestAvatar(data: data, size: size)
                Text(tr("guest.name")).cardFont(.semibold, size * 0.4).foregroundStyle(ink.text).lineLimit(1)
            } else {
                CardAvatar(data: data, ink: ink, size: size)
                VStack(alignment: .leading, spacing: 1) {
                    CardName(data: data, ink: ink, size: size * 0.4)
                    if let handle = data.handle {
                        Text(verbatim: handle).cardFont(.regular, size * 0.33).foregroundStyle(ink.quiet).lineLimit(1)
                    }
                }
            }
        }
    }
}

/// The question above its answer. Whoever sent it is never named.
struct CardQuestion: View {
    let data: ShareCardData
    let text: String
    let ink: CardInk
    var lines = 4

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            CardGuestAvatar(data: data, size: 28)
            Text(verbatim: text).cardFont(.medium, 16)
                .lineSpacing(2)
                .foregroundStyle(ink.text)
                .lineLimit(lines)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 28)
        }
        .padding(.vertical, 11)
        .padding(.leading, 12)
        .padding(.trailing, 16)
        .background(ink.fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// "Come play with me", as a button of the app.
struct CardCall: View {
    let text: String
    let ink: CardInk
    var size: CGFloat = 16

    var body: some View {
        Text(verbatim: text).cardFont(.semibold, size)
            .foregroundStyle(ink.onAccent)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, size * 1.3)
            .frame(height: size * 2.7)
            .background(ink.accent, in: Capsule())
    }
}
