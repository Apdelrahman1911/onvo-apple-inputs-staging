import SwiftUI

/// Two colors and large letters, like a poster on a wall.
struct DuotoneBackdrop: View {
    let data: ShareCardData
    let canvas: ShareCanvas

    var body: some View {
        ZStack(alignment: .top) {
            OnvoColor.lemon
            if let picture = data.duotone {
                CardFill(picture: picture).frame(height: canvas.size.height * (canvas == .story ? 0.6 : 0.56))
                    .overlay { CardDots(color: OnvoColor.lemon, step: 8) { place in max(0, (place.y - 0.62) * 2.6) } }
            } else {
                CardMark(color: OnvoColor.onAction, width: canvas.size.width * 1.24).offset(x: 46, y: canvas == .story ? 90 : 20)
            }
        }
    }
}

struct DuotoneCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onLemon

    var body: some View {
        CardFit { room in
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: canvas.size.height * (canvas == .story ? 0.34 : 0.2))
                VStack(alignment: .leading, spacing: room == .ample ? 12 : 7) {
                    if let asked = data.asked {
                        Text(verbatim: asked).cardFont(.semibold, 15).foregroundStyle(OnvoColor.lemon).lineLimit(room == .ample ? 3 : 1)
                            .padding(.horizontal, 11).padding(.vertical, 7).background(ink.text)
                    }
                    CardWords(text: data.headline, color: ink.text, sizes: room == .ample ? (66, 23) : (42, 17), weight: .extrabold, lines: room == .ample ? 7 : 3)
                    if let details = data.details { Text(verbatim: details).cardFont(.semibold, 17).lineSpacing(2).foregroundStyle(ink.text).lineLimit(2) }
                    Rectangle().fill(ink.text).frame(height: 3)
                    HStack(spacing: 10) {
                        if data.isGame || data.kind == .profile { CardLogo(color: ink.text, height: 26) } else { CardNameLine(data: data, ink: ink) }
                        Spacer(minLength: 0)
                        Text(verbatim: data.kind == .post || data.kind == .question ? data.address : data.call ?? data.address).cardFont(.semibold, 15).foregroundStyle(ink.text).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(.horizontal, 24)
        .padding(.bottom, canvas == .story ? canvas.margins.bottom - 18 : 20)
    }
}
