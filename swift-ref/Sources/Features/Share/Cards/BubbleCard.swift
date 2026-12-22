import SwiftUI

/// Bubble (Plus) — the Q&A as a chat: the guest's question in a light bubble on
/// the left, the author's answer in a brand bubble on the right. A distinct
/// messaging look (not a clone of the card templates).
struct BubbleCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            Color(red: 0.93, green: 0.94, blue: 0.97)

            VStack(alignment: .leading, spacing: 16) {
                HStack { CardChrome.logo(OnvoColor.brand, height: 20); Spacer() }
                Spacer(minLength: 0)
                if data.kind == .post { post } else { profile }
                Spacer(minLength: 0)
                HStack { Spacer(); CardChrome.footer(data, Color(white: 0.5)); Spacer() }
            }
            .padding(28)
        }
    }

    private var post: some View {
        VStack(spacing: 14) {
            if data.hasQuestion {
                HStack(alignment: .bottom, spacing: 8) {
                    CardGuestAvatar(data: data, size: 30)
                    Text(data.question ?? "")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(.black)
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .lineLimit(5)
                    Spacer(minLength: 24)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                Spacer(minLength: 24)
                Text(data.headline ?? "")
                    .font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(OnvoColor.brand, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .lineLimit(8).fixedSize(horizontal: false, vertical: true)
                CardAvatar(data: data, size: 30)
            }
            HStack(spacing: 5) {
                Spacer()
                CardName(data: data, size: 13, color: Color(white: 0.25), sealColor: OnvoColor.brand)
                Text(data.handle).font(.system(size: 12)).foregroundStyle(Color(white: 0.5))
            }
        }
    }

    private var profile: some View {
        VStack(spacing: 14) {
            CardAvatar(data: data, size: 104).overlay(Circle().strokeBorder(.white, lineWidth: 4))
            VStack(spacing: 4) {
                CardName(data: data, size: 22, color: .black, sealColor: OnvoColor.brand)
                Text(data.handle).font(.system(size: 15, weight: .medium)).foregroundStyle(Color(white: 0.5))
            }
            if let h = data.headline, !h.isEmpty {
                Text(h).font(.system(size: 15)).foregroundStyle(Color(white: 0.2))
                    .multilineTextAlignment(.center).lineLimit(4)
            }
            CardCTA(palette: .lightSurface)
        }
        .frame(maxWidth: .infinity)
    }
}
