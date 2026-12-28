import SwiftUI

/// The art as the cover of a record, on its own colors.
struct AlbumCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 26 : 14) {
                cover(room == .ample ? 292 : room == .close ? 200 : 140)
                VStack(spacing: 8) {
                    if let asked = data.asked, room == .ample {
                        Text(verbatim: asked).cardFont(.medium, 16).foregroundStyle(ink.quiet).multilineTextAlignment(.center).lineLimit(2)
                    }
                    CardWords(text: data.headline, color: ink.text, sizes: room == .ample ? (34, 19) : (26, 16), lines: room == .ample ? 4 : 2, alignment: .center)
                    line
                }
                .frame(width: 304)
                CardLogo(color: .white)
            }
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 18)
    }

    @ViewBuilder
    private var line: some View {
        if data.isGame {
            Text(verbatim: data.details ?? "").cardFont(.regular, 17).foregroundStyle(ink.quiet).lineLimit(1)
        } else if let handle = data.handle {
            Text(verbatim: handle).cardFont(.regular, 17).foregroundStyle(ink.quiet).lineLimit(1)
        }
    }

    private func cover(_ side: CGFloat) -> some View {
        Group {
            if let picture = data.picture { CardFill(picture: picture) } else { OnvoColor.lemon.overlay(CardLogo(color: OnvoColor.onAction, height: side * 0.2)) }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side * 0.09, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: side * 0.09, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 0.7) }
        .shadow(color: .black.opacity(0.42), radius: 26, y: 18)
    }
}
