import SwiftUI

/// A trading card with an edge of foil.
struct HoloBackdrop: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            Color.card(0x0A0B10)
            if let colors = data.melted { CardFill(picture: colors).opacity(0.38) }
            RadialGradient(colors: [.card(0xB9A4FF, 0.42), .card(0xB9A4FF, 0)], center: UnitPoint(x: 0.5, y: 0.44), startRadius: 20, endRadius: 330)
            CardGrain(strength: 0.18)
        }
    }
}

struct HoloCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark
    private static let foil: [Color] = [.card(0xD7FF8A), .card(0x8AF5FF), .card(0xB9A4FF), .card(0xFF9BE4), .card(0xFFE08A), .card(0xA8FFCB), .card(0x8AC6FF), .card(0xD7FF8A)]

    var body: some View {
        CardFit { room in
            VStack(spacing: canvas == .story ? 24 : 12) {
                card(room)
                if room != .tight { CardSign(data: data, ink: ink) }
            }
        }
        .padding(.vertical, canvas == .story ? canvas.margins.top - 20 : 14)
    }

    private func card(_ room: CardRoom) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                CardNameLine(data: data, ink: ink, size: 18)
                Spacer(minLength: 6)
                Text(verbatim: number).cardFont(.semibold, 13).foregroundStyle(AngularGradient(colors: Self.foil, center: .center))
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 11)
            picture.frame(height: room == .ample ? 238 : room == .close ? 132 : 76)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { shine.clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)) }
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(AngularGradient(colors: Self.foil, center: .center), lineWidth: 1.6) }
            VStack(alignment: .leading, spacing: 7) {
                if let asked = data.asked { Text(verbatim: asked).cardFont(.regular, 15).foregroundStyle(ink.quiet).lineLimit(room == .ample ? 2 : 1) }
                if data.kind != .profile { CardWords(text: data.headline, color: .white, sizes: room == .ample ? (30, 16) : (22, 14), lines: room == .ample ? 7 : 3) }
                if let details = data.details { Text(verbatim: details).cardFont(.regular, 16).lineSpacing(3).foregroundStyle(data.kind == .profile ? .white : ink.quiet).lineLimit(room == .ample ? 3 : 1) }
            }
            .padding(.horizontal, 6)
            .padding(.top, 14)
            HStack {
                Text(verbatim: data.label).cardFont(.semibold, 13).foregroundStyle(OnvoColor.onAction).padding(.horizontal, 11).frame(height: 27)
                    .background(LinearGradient(colors: Array(Self.foil.prefix(4)), startPoint: .leading, endPoint: .trailing), in: Capsule())
                Spacer()
                ForEach(0..<stars, id: \.self) { _ in CardBurst(points: 4, depth: 0.36).fill(AngularGradient(colors: Self.foil, center: .center)).frame(width: 15, height: 15) }
            }
            .padding(.horizontal, 6)
            .padding(.top, 14)
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 10)
        .background(Color.card(0x15161D), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding(9)
        .background {
            RoundedRectangle(cornerRadius: 33, style: .continuous).fill(AngularGradient(colors: Self.foil + Self.foil.dropFirst(), center: UnitPoint(x: 0.4, y: 0.36)))
                .overlay { RoundedRectangle(cornerRadius: 33, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 1) }
        }
        .frame(width: 298)
        .shadow(color: .card(0xB9A4FF, 0.5), radius: 36, y: 10)
        .rotationEffect(.degrees(canvas == .story ? 2.2 : 0))
    }

    @ViewBuilder
    private var picture: some View {
        if let scene = data.scene ?? data.speaker {
            CardFill(picture: scene)
        } else {
            LinearGradient(colors: Self.foil, startPoint: .topLeading, endPoint: .bottomTrailing).overlay { CardMark(color: OnvoColor.onAction, width: 120) }
        }
    }

    /// Light that breaks on the foil.
    private var shine: some View {
        LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.16), .init(color: .card(0x8AF5FF, 0.4), location: 0.3), .init(color: .card(0xFF9BE4, 0.42), location: 0.42),
                               .init(color: .card(0xFFE08A, 0.32), location: 0.52), .init(color: .white.opacity(0), location: 0.68)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .blendMode(.screen)
    }

    private var number: String {
        var seed = CardSeed(data.address + data.headline)
        return String(format: "%03d / 500", seed.next(499) + 1)
    }
    private var stars: Int { data.isGame ? 5 : data.marks.isEmpty ? 3 : 4 }
}
