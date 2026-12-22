import SwiftUI

/// Minimal (Plus) — clean light paper, left-aligned, a short brand accent bar, the
/// Q&A connector flat on the page (no card). Print/editorial.
struct MinimalCard: View {
    let data: ShareCardData

    var body: some View {
        ZStack {
            Color(red: 0.97, green: 0.97, blue: 0.98)

            VStack(alignment: .leading, spacing: 0) {
                CardChrome.logo(OnvoColor.brand, height: 20)
                Spacer(minLength: 0)
                RoundedRectangle(cornerRadius: 2).fill(OnvoColor.brand)
                    .frame(width: 44, height: 4).padding(.bottom, 18)
                if data.kind == .post {
                    QAConnectorBlock(data: data, palette: .minimal)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        CardAvatar(data: data, size: 76)
                        VStack(alignment: .leading, spacing: 3) {
                            CardName(data: data, size: 22, color: .black, sealColor: OnvoColor.brand)
                            Text(data.handle).font(.system(size: 14)).foregroundStyle(Color(white: 0.5))
                        }
                        if let h = data.headline, !h.isEmpty {
                            Text(h).font(.system(size: 15)).foregroundStyle(Color(white: 0.2)).lineLimit(4)
                        }
                        CardCTA(palette: .minimal)
                    }
                }
                Spacer(minLength: 0)
                CardChrome.footer(data, Color(white: 0.5))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(38)
        }
    }
}
