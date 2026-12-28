import SwiftUI

/// The art fills the picture, and wide art melts into its own colors, as at the top of a game page.
struct CinemaBackdrop: View {
    let data: ShareCardData
    let canvas: ShareCanvas

    var body: some View {
        ZStack(alignment: .top) {
            MeltedBackdrop(data: data, shade: 0.12)
            if let art = data.picture {
                let height = Self.height(of: art, on: canvas)
                CardFill(picture: art)
                    .frame(width: canvas.size.width, height: height)
                    .mask {
                        LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: height < canvas.size.height ? 0.66 : 1),
                                               .init(color: .black.opacity(height < canvas.size.height ? 0 : 1), location: 1)],
                                       startPoint: .top, endPoint: .bottom)
                    }
            }
            LinearGradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .black.opacity(0), location: 0.2),
                                   .init(color: .black.opacity(0), location: 0.38), .init(color: .black.opacity(0.62), location: 0.7),
                                   .init(color: .black.opacity(0.86), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    /// Wide art would be cut to a narrow strip on a tall picture.
    static func height(of art: UIImage, on canvas: ShareCanvas) -> CGFloat {
        let ratio = art.size.width / max(art.size.height, 1)
        return ratio > canvas.ratio * 1.4 ? min(canvas.size.width / ratio * 1.85, canvas.size.height * 0.74) : canvas.size.height
    }
}

struct CinemaCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardLogo(color: .white).frame(maxWidth: .infinity)
            Spacer(minLength: 12)
            VStack(alignment: .leading, spacing: canvas == .square ? 10 : 14) {
                if let asked = data.asked { CardQuestion(data: data, text: asked, ink: ink, lines: canvas == .story ? 4 : 2) }
                CardWords(text: data.headline, color: ink.text, sizes: sizes, lines: canvas == .story ? 7 : 4)
                if let details = data.details {
                    Text(verbatim: details).cardFont(.regular, 17).lineSpacing(3).foregroundStyle(ink.quiet).lineLimit(3)
                }
                foot.padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, canvas.margins.top)
        .padding(.bottom, canvas.margins.bottom)
    }

    private var sizes: (few: CGFloat, many: CGFloat) {
        let large: CGFloat = data.isGame || data.kind == .profile ? 50 : 38
        return canvas == .story ? (large, 20) : (large * 0.84, 18)
    }

    @ViewBuilder
    private var foot: some View {
        if let call = data.call, data.kind != .messageLink {
            HStack(spacing: 14) {
                CardCall(text: call, ink: ink)
                Text(verbatim: data.kind == .profile ? data.handle ?? "" : data.address).cardFont(.medium, 15).foregroundStyle(ink.quiet).lineLimit(1)
            }
        } else {
            CardByline(data: data, ink: ink)
        }
    }
}
