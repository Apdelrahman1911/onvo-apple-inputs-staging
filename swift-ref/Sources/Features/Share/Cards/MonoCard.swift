import SwiftUI

/// Mono (Plus) — ink on paper. Pure black-and-white, a bold editorial quote with a
/// heavy rule; no brand colour anywhere. Timeless and typographic.
struct MonoCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            Color(red: 0.98, green: 0.98, blue: 0.97)

            VStack(alignment: .leading, spacing: 0) {
                CardChrome.logo(.black, height: 20)
                Spacer(minLength: 0)
                if data.kind == .post { post } else { profile }
                Spacer(minLength: 0)
                Rectangle().fill(.black).frame(height: 2).padding(.bottom, 14)
                CardChrome.footer(data, .black)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(40)
        }
    }

    private var post: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: "quote.opening")
                .font(.system(size: 52, weight: .black)).foregroundStyle(.black)
            if data.hasQuestion {
                Text(data.question ?? "")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color(white: 0.45))
                    .lineLimit(3).padding(.top, 6)
            }
            Text(data.headline ?? "")
                .font(.system(size: 26, weight: .heavy, design: .serif)).foregroundStyle(.black)
                .lineLimit(7).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
            HStack(spacing: 10) {
                CardAvatar(data: data, size: 38)
                    .overlay(Circle().strokeBorder(.black, lineWidth: 1.5))
                VStack(alignment: .leading, spacing: 1) {
                    CardName(data: data, size: 15, color: .black, sealColor: .black)
                    Text(data.handle).font(.system(size: 12)).foregroundStyle(Color(white: 0.5))
                }
            }
            .padding(.top, 22)
        }
    }

    private var profile: some View {
        VStack(alignment: .leading, spacing: 14) {
            CardAvatar(data: data, size: 88).overlay(Circle().strokeBorder(.black, lineWidth: 2))
            VStack(alignment: .leading, spacing: 3) {
                CardName(data: data, size: 26, color: .black, sealColor: .black)
                Text(data.handle).font(.system(size: 15, weight: .medium)).foregroundStyle(Color(white: 0.5))
            }
            if let h = data.headline, !h.isEmpty {
                Text(h).font(.system(size: 15, design: .serif)).foregroundStyle(Color(white: 0.2)).lineLimit(4)
            }
            CardCTA(palette: .mono)
        }
    }
}
