import SwiftUI

/// Large words on one color.
struct StatementCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    let ink: CardInk

    var body: some View {
        CardFit { room in
            VStack(alignment: .leading, spacing: 0) {
                top(room)
                Spacer(minLength: 14)
                main(room)
                Spacer(minLength: 14)
                foot
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 28)
        .padding(.top, canvas.margins.top)
        .padding(.bottom, canvas.margins.bottom)
    }

    private var isPerson: Bool { data.kind == .profile || data.kind == .messageLink }

    private func top(_ room: CardRoom) -> some View {
        HStack {
            if data.isGame || data.kind == .profile { CardLogo(color: ink.text, height: 30) } else { CardByline(data: data, ink: ink) }
            Spacer(minLength: 12)
            if !data.isGame, data.kind != .profile { CardLogo(color: ink.text, height: 24) }
        }
    }

    private func main(_ room: CardRoom) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if data.isGame, let art = data.art { CardArt(picture: art, ratio: room == .tight ? 2.4 : 16 / 9, radius: 24) }
            if data.kind == .profile { CardAvatar(data: data, ink: ink, size: room == .ample ? 148 : room == .close ? 104 : 72) }
            if let asked = data.asked { CardQuestion(data: data, text: asked, ink: ink, lines: room == .ample ? 5 : 2) }
            VStack(alignment: .leading, spacing: 8) {
                CardWords(text: data.headline, color: ink.text, sizes: sizes(room), lines: room == .ample ? 9 : 4)
                if let details = data.details {
                    Text(verbatim: details).cardFont(.regular, 18).lineSpacing(3).foregroundStyle(ink.quiet).lineLimit(room == .ample ? 4 : 2)
                }
            }
            if data.kind == .post, let art = data.art, room != .tight { CardArt(picture: art, ratio: room == .ample ? nil : 2.2, radius: 24) }
        }
    }

    private func sizes(_ room: CardRoom) -> (few: CGFloat, many: CGFloat) {
        switch room {
        case .ample: (54, 22)
        case .close: (42, 19)
        case .tight: (32, 16)
        }
    }

    private var foot: some View {
        HStack(spacing: 14) {
            if let call = data.call, data.kind != .messageLink { CardCall(text: call, ink: ink) }
            Text(verbatim: data.address).cardFont(.medium, 15).foregroundStyle(ink.quiet).lineLimit(1)
        }
    }
}
