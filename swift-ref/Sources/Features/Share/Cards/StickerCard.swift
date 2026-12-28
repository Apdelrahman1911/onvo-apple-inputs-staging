import SwiftUI

/// The face or the cover cut out with a white edge, and what it says as a speech bubble.
struct StickerCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 30 : 14) {
                Group {
                    if data.isGame { game(room) } else { person(room) }
                }
                .compositingGroup()
                .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
                if room != .tight { CardSign(data: data, ink: .onLemon) }
            }
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 16)
    }

    private func person(_ room: CardRoom) -> some View {
        let size: CGFloat = room == .ample ? 214 : room == .close ? 150 : 112
        return VStack(spacing: -8) {
            CardWords(text: data.kind == .profile ? data.call ?? data.headline : data.headline, color: OnvoColor.onAction, sizes: room == .ample ? (30, 18) : (22, 15),
                      lines: room == .ample ? 7 : 3, alignment: .center)
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
                .background(.white, in: SpeechBubble())
                .padding(.bottom, 26)
                .frame(maxWidth: 300)
                .rotationEffect(.degrees(-2))
            Group {
                if data.kind == .question { CardGuestAvatar(data: data, size: size) } else { CardAvatar(data: data, ink: .onDark, size: size) }
            }
            .padding(9)
            .background(.white, in: Circle())
            .overlay(alignment: .bottom) { plate(size).offset(y: 14) }
        }
        .padding(.bottom, 14)
    }

    private func plate(_ size: CGFloat) -> some View {
        Group {
            if data.kind == .question {
                Text(tr("guest.name")).cardFont(.semibold, size > 150 ? 22 : 17).foregroundStyle(.white)
            } else {
                CardName(data: data, ink: .onDark, size: size > 150 ? 22 : 17)
            }
        }
        .padding(.horizontal, 18)
        .frame(height: size > 150 ? 46 : 36)
        .background(OnvoColor.onAction, in: Capsule())
        .frame(maxWidth: 270)
        .rotationEffect(.degrees(-3))
    }

    private func game(_ room: CardRoom) -> some View {
        VStack(spacing: -16) {
            Group {
                if let art = data.art { CardFill(picture: art) } else { OnvoColor.onAction }
            }
            .frame(width: 296, height: room == .ample ? 216 : 150)
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
            .padding(8)
            .background(.white, in: RoundedRectangle(cornerRadius: 42, style: .continuous))
            .rotationEffect(.degrees(-4))
            CardWords(text: data.headline, color: .white, sizes: (32, 20), lines: 1, alignment: .center)
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
                .background(OnvoColor.onAction, in: Capsule())
                .frame(maxWidth: 320)
                .rotationEffect(.degrees(2))
            Text(verbatim: data.call ?? "").cardFont(.semibold, 18).foregroundStyle(OnvoColor.onAction).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 22)
                .frame(height: 46)
                .background(.white, in: Capsule())
                .frame(maxWidth: 300)
                .rotationEffect(.degrees(-3))
                .padding(.top, 28)
        }
    }
}

/// A round bubble with a tail in the middle of its lower edge.
private struct SpeechBubble: Shape {
    func path(in rect: CGRect) -> Path {
        var tail = Path()
        tail.move(to: CGPoint(x: rect.midX - 17, y: rect.maxY - 6))
        tail.addQuadCurve(to: CGPoint(x: rect.midX + 3, y: rect.maxY + 19), control: CGPoint(x: rect.midX - 5, y: rect.maxY + 6))
        tail.addQuadCurve(to: CGPoint(x: rect.midX + 19, y: rect.maxY - 6), control: CGPoint(x: rect.midX + 13, y: rect.maxY + 12))
        tail.closeSubpath()
        return RoundedRectangle(cornerRadius: min(30, rect.height / 2), style: .continuous).path(in: rect).union(tail)
    }
}
