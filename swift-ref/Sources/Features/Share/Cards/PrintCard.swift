import SwiftUI

/// A photo print. The words stand on its white edge.
struct PrintCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onLight

    var body: some View {
        CardFit { room in
            VStack(alignment: .leading, spacing: 14) {
                photo.frame(width: 268, height: room == .ample ? 300 : room == .close ? 210 : 150)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    CardWords(text: data.headline, color: ink.text, sizes: room == .ample ? (27, 16) : (22, 15), lines: room == .ample ? 4 : 2)
                    HStack {
                        Text(verbatim: line).cardFont(.regular, 15).foregroundStyle(ink.quiet).lineLimit(1)
                        Spacer(minLength: 8)
                        CardLogo(color: ink.text, height: 20)
                    }
                }
                .padding(.horizontal, 4)
            }
            .frame(width: 268)
            .padding(16)
            .padding(.bottom, room == .ample ? 8 : 0)
            .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .compositingGroup()
            .shadow(color: .black.opacity(0.34), radius: 24, y: 16)
            .rotationEffect(.degrees(canvas == .story ? -3.5 : -2))
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 20)
    }

    @ViewBuilder
    private var photo: some View {
        if let picture = data.picture { CardFill(picture: picture) } else { OnvoColor.lemon }
    }

    private var line: String { data.isGame ? data.details ?? data.address : data.handle ?? data.address }
}
