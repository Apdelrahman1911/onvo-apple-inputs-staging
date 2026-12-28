import SwiftUI

/// A ticket: the art, what it is for, and the code to get in.
struct PassCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark
    private static let width: CGFloat = 300

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 26 : 14) {
                VStack(spacing: 0) {
                    front(room)
                    stub(room)
                }
                .frame(width: Self.width)
                if room != .tight { CardLogo(color: .white) }
            }
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 16)
    }

    private func front(_ room: CardRoom) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            band.frame(height: room == .ample ? 206 : room == .close ? 136 : 84).clipped()
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: kind).cardFont(.semibold, 13).foregroundStyle(ink.accent)
                if data.isGame {
                    CardWords(text: data.headline, color: ink.text, sizes: (30, 22), lines: 2)
                } else {
                    CardName(data: data, ink: ink, size: 28)
                }
                if let line = data.isGame ? data.details : data.handle {
                    Text(verbatim: line).cardFont(.regular, 16).foregroundStyle(ink.quiet).lineLimit(1)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, data.isGame ? 18 : room == .tight ? 34 : 46)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .topLeading) {
                if !data.isGame {
                    CardAvatar(data: data, ink: ink, size: room == .tight ? 60 : 78)
                        .padding(4)
                        .background(OnvoColor.CardTone.night, in: Circle())
                        .offset(x: 18, y: room == .tight ? -36 : -46)
                }
            }
        }
        .background(OnvoColor.CardTone.night)
        .clipShape(TicketPart(torn: .bottom))
    }

    @ViewBuilder
    private var band: some View {
        if let art = data.art {
            CardFill(picture: art)
        } else if let colors = data.melted {
            CardFill(picture: colors).overlay(Color.black.opacity(0.08))
        } else {
            OnvoColor.lemon
        }
    }

    private func stub(_ room: CardRoom) -> some View {
        let side: CGFloat = room == .ample ? 104 : room == .close ? 84 : 66
        return HStack(spacing: 16) {
            if let code = data.code {
                Image(uiImage: code).resizable().interpolation(.high).scaledToFit()
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: data.call ?? "").cardFont(.semibold, 18).foregroundStyle(ink.text).lineLimit(2).minimumScaleFactor(0.8)
                Text(verbatim: data.code == nil ? data.address : tr("share.pass.scan")).cardFont(.regular, 14).foregroundStyle(ink.quiet).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, room == .tight ? 14 : 20)
        .background(OnvoColor.CardTone.night)
        .clipShape(TicketPart(torn: .top))
        .overlay(alignment: .top) {
            Line().stroke(.white.opacity(0.26), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, dash: [1, 7])).frame(height: 1).padding(.horizontal, 24)
        }
    }

    private var kind: String {
        switch data.kind {
        case .room: tr("share.pass.room")
        case .invite: tr("share.pass.invite")
        case .game: tr("share.pass.game")
        case .messageLink: tr("share.pass.message")
        default: tr("share.pass.player")
        }
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// One half of a ticket: round on the outside, with a bite on both sides where it is torn.
private struct TicketPart: Shape {
    enum Torn { case top, bottom }

    let torn: Torn
    private let radius: CGFloat = 34
    private let bite: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        let outer = torn == .bottom
            ? UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
            : UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
        let y = torn == .bottom ? rect.maxY : rect.minY
        var bites = Path()
        for x in [rect.minX, rect.maxX] {
            bites.addEllipse(in: CGRect(x: x - bite, y: y - bite, width: bite * 2, height: bite * 2))
        }
        return outer.path(in: rect).subtracting(bites)
    }
}
