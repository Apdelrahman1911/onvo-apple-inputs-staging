import SwiftUI

/// The question and its answer as two messages.
struct ChatCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 26 : 14) {
                VStack(spacing: 14) {
                    if let question = data.question { asked(question, room) }
                    if data.kind == .question {
                        CardCall(text: data.call ?? "", ink: ink).frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 6)
                    } else {
                        answer(room)
                    }
                }
                .frame(width: 316)
                CardSign(data: data, ink: ink)
            }
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 18)
    }

    private func asked(_ text: String, _ room: CardRoom) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            CardGuestAvatar(data: data, size: 36)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("guest.name")).cardFont(.regular, 13).foregroundStyle(ink.quiet)
                bubble(text, sizes: data.kind == .question ? (32, 19) : (23, 17), lines: room == .ample ? 9 : 3, color: ink.text)
                    .background(OnvoColor.CardTone.raised, in: UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 8, bottomTrailingRadius: 26,
                                                                                     topTrailingRadius: 26, style: .continuous))
            }
            Spacer(minLength: 18)
        }
    }

    private func answer(_ room: CardRoom) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            Spacer(minLength: 18)
            VStack(alignment: .trailing, spacing: 6) {
                if let art = data.art, room != .tight { CardArt(picture: art, ratio: room == .ample ? nil : 1.9, radius: 24) }
                bubble(data.words ?? data.headline, sizes: (26, 17), lines: room == .ample ? 9 : 3, color: OnvoColor.onAction)
                    .background(OnvoColor.lemon, in: UnevenRoundedRectangle(topLeadingRadius: 26, bottomLeadingRadius: 26, bottomTrailingRadius: 8,
                                                                            topTrailingRadius: 26, style: .continuous))
            }
            CardAvatar(data: data, ink: ink, size: 36)
        }
    }

    private func bubble(_ text: String, sizes: (few: CGFloat, many: CGFloat), lines: Int, color: Color) -> some View {
        CardWords(text: text, color: color, sizes: sizes, weight: .medium, lines: lines)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
    }
}
