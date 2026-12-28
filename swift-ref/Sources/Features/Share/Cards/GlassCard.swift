import SwiftUI

/// How much of a piece there is room for. The largest version that fits is drawn.
enum CardRoom: CaseIterable { case ample, close, tight }

/// Tries the roomy version first.
struct CardFit<Content: View>: View {
    @ViewBuilder let content: (CardRoom) -> Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content(.ample)
            content(.close)
            content(.tight)
        }
    }
}

/// A piece as the app shows it, on glass.
struct GlassCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 24 : 14) {
                piece(room)
                    .padding(22)
                    .frame(width: 308)
                    .background(CardGlass())
                CardSign(data: data, ink: ink)
            }
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 18)
    }

    @ViewBuilder
    private func piece(_ room: CardRoom) -> some View {
        switch data.kind {
        case .post, .story: post(room)
        case .question: question(room)
        case .profile, .messageLink: person(room)
        case .game, .invite, .room: game(room)
        }
    }

    private func post(_ room: CardRoom) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            CardByline(data: data, ink: ink)
            if let asked = data.asked { CardQuestion(data: data, text: asked, ink: ink, lines: room == .ample ? 5 : 2) }
            CardWords(text: data.headline, color: ink.text, sizes: room == .ample ? (30, 18) : (24, 16), weight: .medium, lines: room == .ample ? 9 : 4)
            if let art = data.art, room != .tight { CardArt(picture: art, ratio: room == .ample ? nil : 2.1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func question(_ room: CardRoom) -> some View {
        VStack(spacing: 18) {
            CardGuestAvatar(data: data, size: room == .ample ? 68 : 48)
            CardWords(text: data.headline, color: ink.text, sizes: room == .ample ? (34, 20) : (26, 16), lines: room == .tight ? 4 : 8, alignment: .center)
            if let call = data.call { CardCall(text: call, ink: ink) }
        }
        .frame(maxWidth: .infinity)
    }

    private func person(_ room: CardRoom) -> some View {
        VStack(spacing: room == .ample ? 18 : 12) {
            CardAvatar(data: data, ink: ink, size: room == .ample ? 132 : room == .close ? 92 : 64)
            VStack(spacing: 4) {
                CardName(data: data, ink: ink, size: room == .ample ? 30 : 24)
                if let handle = data.handle { Text(verbatim: handle).cardFont(.regular, 16).foregroundStyle(ink.quiet) }
            }
            if data.kind == .profile, let bio = data.details, room != .tight {
                Text(verbatim: bio).cardFont(.regular, 17).lineSpacing(3).foregroundStyle(ink.text)
                    .multilineTextAlignment(.center).lineLimit(room == .ample ? 4 : 2)
            }
            if let call = data.call { CardCall(text: call, ink: ink) }
        }
        .frame(maxWidth: .infinity)
    }

    private func game(_ room: CardRoom) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if let art = data.art { CardArt(picture: art, ratio: room == .tight ? 2.4 : 16 / 9) }
            VStack(alignment: .leading, spacing: 5) {
                CardWords(text: data.headline, color: ink.text, sizes: (30, 22), lines: 2)
                if let details = data.details { Text(verbatim: details).cardFont(.regular, 16).foregroundStyle(ink.quiet).lineLimit(2) }
            }
            if let call = data.call { CardCall(text: call, ink: ink).frame(maxWidth: .infinity, alignment: .leading) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Glass that survives the export: light on its upper edge and a clear body.
struct CardGlass: View {
    var radius: CGFloat = 38

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        shape.fill(LinearGradient(colors: [.white.opacity(0.2), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: 1)
            }
    }
}
