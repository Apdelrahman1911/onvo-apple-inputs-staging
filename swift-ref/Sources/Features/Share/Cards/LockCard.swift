import SwiftUI

/// The art as a wallpaper, and the piece as the message that has just arrived.
struct LockBackdrop: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            if let picture = data.scene { CardFill(picture: picture) } else { MeltedBackdrop(data: data, shade: 0) }
            LinearGradient(stops: [.init(color: .black.opacity(0.42), location: 0), .init(color: .black.opacity(0.08), location: 0.42), .init(color: .black.opacity(0.55), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}

struct LockCard: View {
    let data: ShareCardData
    let canvas: ShareCanvas
    private let ink = CardInk.onDark

    var body: some View {
        CardFit { room in
            VStack(spacing: 0) {
                if room != .tight { clock(room) }
                Spacer(minLength: 16)
                note(room)
                if let call = data.call, data.kind != .messageLink { CardCall(text: call, ink: ink).padding(.top, room == .ample ? 34 : 18) }
                Spacer(minLength: 12).frame(maxHeight: canvas == .story ? 40 : 14)
                CardSign(data: data, ink: ink)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 22)
        .padding(.top, canvas.margins.top - (canvas == .story ? 4 : 6))
        .padding(.bottom, canvas.margins.bottom - 8)
    }

    private func clock(_ room: CardRoom) -> some View {
        VStack(spacing: 0) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLocale.current.format()))).font(.system(size: room == .ample ? 19 : 14, weight: .semibold))
            Text(Date.now.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute().locale(AppLocale.current.format())))
                .font(.system(size: room == .ample ? 96 : 54, weight: .semibold, design: .rounded))
                .tracking(-2)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.25), radius: 12)
    }

    private func note(_ room: CardRoom) -> some View {
        HStack(alignment: .top, spacing: 12) {
            CardMark(color: OnvoColor.onAction, width: 29).frame(width: 44, height: 44)
                .background(OnvoColor.lemon, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if data.kind != .messageLink { CardNameLine(data: data, ink: ink) } else { Text(verbatim: "ONVO").cardFont(.semibold, 17).foregroundStyle(.white) }
                    Spacer(minLength: 8)
                    Text(verbatim: "ONVO").cardFont(.medium, 13).foregroundStyle(ink.quiet).opacity(data.kind == .messageLink ? 0 : 1)
                }
                if let asked = data.asked { Text(verbatim: asked).cardFont(.regular, 15).foregroundStyle(ink.quiet).lineLimit(room == .ample ? 3 : 1) }
                CardWords(text: data.kind == .profile ? data.details ?? data.handle ?? "" : data.headline, color: .white, sizes: room == .ample ? (24, 17) : (20, 15), weight: .medium, lines: room == .ample ? 9 : 4)
                if data.isGame, let details = data.details { Text(verbatim: details).cardFont(.regular, 15).foregroundStyle(ink.quiet).lineLimit(1) }
            }
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { plate(26, 0.34) }
        // Older ones look out below it. Only their lower edge is drawn, or they would show through.
        .overlay(alignment: .bottom) { edge(0.3).padding(.horizontal, 16).offset(y: 11) }
        .overlay(alignment: .bottom) { edge(0.18).padding(.horizontal, 32).offset(y: 21) }
    }

    private func edge(_ strength: Double) -> some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16, style: .continuous).fill(Color.card(0x14160F, 0.36))
            .overlay { UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16, style: .continuous).fill(.white.opacity(strength)) }
            .frame(height: 9)
    }

    private func plate(_ radius: CGFloat, _ strength: Double) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.card(0x14160F, 0.42)).overlay {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.white.opacity(strength * 0.42))
        }
        .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.2), lineWidth: 0.7) }
    }
}

/// A name in one line, or that nobody gave one.
struct CardNameLine: View {
    let data: ShareCardData
    let ink: CardInk
    var size: CGFloat = 17

    var body: some View {
        if data.kind == .question { Text(tr("guest.name")).cardFont(.semibold, size).foregroundStyle(ink.text).lineLimit(1) } else { CardName(data: data, ink: ink, size: size) }
    }
}
