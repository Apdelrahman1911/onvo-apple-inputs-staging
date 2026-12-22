import SwiftUI

/// Retro (Plus) — a bold, poster-like block layout with chunky rounded type, a
/// squircle avatar and playful offset shapes. Warm 70s palette; loud and fun.
struct RetroCard: View {
    let data: ShareCardData

    private let bg = Color(red: 0.94, green: 0.46, blue: 0.22)      // burnt orange
    private let paper = Color(red: 0.98, green: 0.94, blue: 0.85)   // cream
    private let ink = Color(red: 0.18, green: 0.12, blue: 0.08)     // espresso

    var body: some View {
        ZStack {
            bg
            // Offset retro shapes (a low sun + a floating dot).
            Circle().fill(Color(red: 0.98, green: 0.80, blue: 0.35))
                .frame(width: 240, height: 240).offset(x: 120, y: -230)
            Circle().strokeBorder(paper.opacity(0.6), lineWidth: 6)
                .frame(width: 90, height: 90).offset(x: -130, y: 210)

            VStack(spacing: 18) {
                HStack { CardChrome.logo(paper, height: 26); Spacer() }
                Spacer(minLength: 0)
                content
                Spacer(minLength: 0)
                HStack { CardChrome.footer(data, paper); Spacer() }
            }
            .padding(.vertical, 40).padding(.horizontal, 30)
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            squircleAvatar
            if data.kind == .post {
                if data.hasQuestion {
                    Text(data.question ?? "")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(bg)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color(red: 0.98, green: 0.80, blue: 0.35), in: Capsule())
                        .lineLimit(2)
                }
                Text(data.headline ?? "")
                    .font(.system(size: 27, weight: .black, design: .rounded)).foregroundStyle(ink)
                    .lineLimit(6).fixedSize(horizontal: false, vertical: true)
            } else {
                if let h = data.headline, !h.isEmpty {
                    Text(h).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(ink)
                        .lineLimit(4).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                CardName(data: data, size: 17, color: ink, sealColor: bg)
                Text(data.handle).font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.opacity(0.6))
            }
            if data.kind == .profile {
                Text(tr("share.cardCta"))
                    .font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(paper)
                    .padding(.horizontal, 20).padding(.vertical, 11)
                    .background(ink, in: Capsule())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(paper, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    /// A rounded-square avatar (photo or brand-gradient initials) for the poster look.
    private var squircleAvatar: some View {
        Group {
            if let img = data.avatar {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    bg
                    Text(data.initial).font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(paper)
                }
            }
        }
        .frame(width: 80, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(ink, lineWidth: 2.5))
    }
}
