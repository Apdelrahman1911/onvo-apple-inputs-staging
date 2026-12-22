import SwiftUI

/// Noir (Plus) — near-black, no card. A big quotation mark over the answer with a
/// small author byline; the question reads as a quiet line above. Moody, editorial.
struct NoirCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.07)
            RadialGradient(colors: [OnvoColor.brand.opacity(0.40), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 380)
            RadialGradient(colors: [OnvoColor.brandGradientEnd.opacity(0.30), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 320)

            VStack(alignment: .leading, spacing: 0) {
                CardChrome.logo(.white)
                Spacer(minLength: 0)
                if data.kind == .post { post } else { profile }
                Spacer(minLength: 0)
                CardChrome.footer(data, .white.opacity(0.6))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 46).padding(.horizontal, 30)
        }
    }

    private var post: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "quote.opening")
                .font(.system(size: 44, weight: .bold)).foregroundStyle(OnvoColor.brand)
            if data.hasQuestion {
                Text(data.question ?? "")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(.white.opacity(0.55))
                    .lineLimit(3).padding(.top, 8)
            }
            Text(data.headline ?? "")
                .font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(.white)
                .lineLimit(7).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
            HStack(spacing: 9) {
                CardAvatar(data: data, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    CardName(data: data, size: 14, color: .white, sealColor: OnvoColor.brand)
                    Text(data.handle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                }
            }
            .padding(.top, 20)
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardAvatar(data: data, size: 84).overlay(Circle().strokeBorder(.white.opacity(0.2), lineWidth: 4))
            VStack(alignment: .leading, spacing: 3) {
                CardName(data: data, size: 24, color: .white, sealColor: OnvoColor.brand)
                Text(data.handle).font(.system(size: 15)).foregroundStyle(.white.opacity(0.6))
            }
            if let h = data.headline, !h.isEmpty {
                Text(h).font(.system(size: 15)).foregroundStyle(.white.opacity(0.85)).lineLimit(4)
            }
            CardCTA(palette: .noir)
        }
    }
}
