import SwiftUI
import UIKit

/// Per-template colour scheme. Templates set these so shared atoms draw correctly
/// on any background (light surface, dark, glass, editorial, etc.).
struct CardPalette {
    var primaryText: Color
    var secondaryText: Color
    var chipBackground: Color
    var accent: Color = OnvoColor.brand
    var avatarRing: Color = .white
    var ctaText: Color = .white
    var connector: Color = Color.gray.opacity(0.4)

    static let lightSurface = CardPalette(
        primaryText: .black, secondaryText: Color(white: 0.45),
        chipBackground: Color(white: 0.94), connector: Color(white: 0.78))
    static let minimal = CardPalette(
        primaryText: Color(white: 0.08), secondaryText: Color(white: 0.5),
        chipBackground: Color(white: 0.91), connector: Color(white: 0.75))
    static let noir = CardPalette(
        primaryText: .white, secondaryText: .white.opacity(0.6),
        chipBackground: .white.opacity(0.08), accent: OnvoColor.brand,
        avatarRing: .white.opacity(0.2), connector: .white.opacity(0.25))
    static let glass = CardPalette(
        primaryText: .white, secondaryText: .white.opacity(0.78),
        chipBackground: .white.opacity(0.16), accent: .white,
        avatarRing: .white.opacity(0.55), ctaText: OnvoColor.brand, connector: .white.opacity(0.4))

    /// Pure monochrome (Mono) — no brand colour anywhere, ink on paper.
    static let mono = CardPalette(
        primaryText: .black, secondaryText: Color(white: 0.5),
        chipBackground: Color(white: 0.93), accent: .black,
        avatarRing: .black, ctaText: .white, connector: Color(white: 0.8))

    /// White content laid directly on a dark/vivid gradient (no card) — used by the
    /// borderless "scenery" templates so text stays legible on colour.
    static let onDark = CardPalette(
        primaryText: .white, secondaryText: .white.opacity(0.72),
        chipBackground: .white.opacity(0.16), accent: .white,
        avatarRing: .white.opacity(0.55), ctaText: .black, connector: .white.opacity(0.45))

    /// White-on-gradient, like `onDark`, but with a per-template accent tint (the
    /// seal, CTA fill and profile-ring colour). Lets each scenery card carry its
    /// own colour signature while sharing one clean, legible base.
    static func onColor(accent: Color, ctaText: Color = .black) -> CardPalette {
        CardPalette(primaryText: .white, secondaryText: .white.opacity(0.72),
                    chipBackground: .white.opacity(0.16), accent: accent,
                    avatarRing: .white.opacity(0.6), ctaText: ctaText, connector: .white.opacity(0.4))
    }
}

/// A large, feathered radial glow — a soft light source. Built on `RadialGradient`
/// (which renders reliably in `ImageRenderer`, unlike heavy `.blur`) so exports
/// stay crisp. Stack a few in different hues/positions over a dark base for a
/// premium mesh-gradient backdrop — the finish shared by the scenery templates.
struct SoftGlow: View {
    var color: Color
    var center: UnitPoint = .center
    var radius: CGFloat = 300
    var body: some View {
        RadialGradient(colors: [color, color.opacity(0)],
                       center: center, startRadius: 0, endRadius: radius)
    }
}

enum CardChrome {
    /// The onvo wordmark logo (tintable template asset), tinted per template.
    static func logo(_ tint: Color, height: CGFloat = 21) -> some View {
        Image("OnvoWordmark").renderingMode(.template).resizable().scaledToFit()
            .frame(height: height).foregroundStyle(tint)
    }
    static func footer(_ data: ShareCardData, _ tint: Color) -> some View {
        Text(data.footer)
            .font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(tint)
    }
}

/// The author's avatar (photo, or a brand-gradient initials fallback).
struct CardAvatar: View {
    let data: ShareCardData
    var size: CGFloat = 96
    var body: some View {
        Group {
            if let img = data.avatar {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [OnvoColor.brandGradientStart, OnvoColor.brandGradientEnd],
                                   startPoint: .top, endPoint: .bottom)
                    Text(data.initial).font(.system(size: size * 0.42, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
    }
}

/// The real ONVO Guest avatar that asked the question (the same image used in the
/// post), or a neutral guest glyph when none is available.
struct CardGuestAvatar: View {
    let data: ShareCardData
    var size: CGFloat = 32
    var body: some View {
        Group {
            if let img = data.guestAvatar {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    Color(white: 0.85)
                    Image(systemName: "theatermasks.fill")
                        .font(.system(size: size * 0.42)).foregroundStyle(Color(white: 0.5))
                }
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
    }
}

/// Name + verified seal in a given colour/size.
struct CardName: View {
    let data: ShareCardData
    var size: CGFloat = 20
    var color: Color = .black
    var sealColor: Color = OnvoColor.brand
    var body: some View {
        HStack(spacing: 5) {
            Text(data.displayName)
                .font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(color).lineLimit(1)
            if data.verified {
                Image(systemName: "checkmark.seal.fill").font(.system(size: size * 0.72)).foregroundStyle(sealColor)
            }
        }
    }
}

/// The "Ask me anything" pill (profile cards).
struct CardCTA: View {
    let palette: CardPalette
    var body: some View {
        Text(tr("share.cardCta"))
            .font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(palette.ctaText)
            .padding(.horizontal, 22).padding(.vertical, 11)
            .background(palette.accent, in: Capsule())
    }
}

/// Q&A with a real guest avatar → answer-author avatar connector rail (the post's
/// two participants, linked image-to-image). Used by the card-surface templates.
struct QAConnectorBlock: View {
    let data: ShareCardData
    let palette: CardPalette
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if data.hasQuestion {
                HStack(alignment: .top, spacing: 10) {
                    CardGuestAvatar(data: data, size: 32)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(OnvoConfig.Brand.guestName)
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.secondaryText)
                        Text(data.question ?? "")
                            .font(.system(size: 15, weight: .medium)).foregroundStyle(palette.primaryText).lineLimit(4)
                    }
                    Spacer(minLength: 0)
                }
                // A SHORT connector stub between the two avatars (not a full-height rail).
                Rectangle().fill(palette.connector).frame(width: 2, height: 14)
                    .padding(.leading, 15).padding(.vertical, 4)
            }
            HStack(alignment: .top, spacing: 10) {
                CardAvatar(data: data, size: 32)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        CardName(data: data, size: 15, color: palette.primaryText, sealColor: palette.accent)
                        Text(data.handle).font(.system(size: 13)).foregroundStyle(palette.secondaryText).lineLimit(1)
                    }
                    if let h = data.headline, !h.isEmpty {
                        Text(h).font(.system(size: 16, weight: .medium)).foregroundStyle(palette.primaryText)
                            .lineLimit(8).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// Centered profile identity block (avatar, name, handle, bio, CTA).
struct ProfileIdentityBlock: View {
    let data: ShareCardData
    let palette: CardPalette
    var avatarSize: CGFloat = 104
    var body: some View {
        VStack(spacing: 14) {
            CardAvatar(data: data, size: avatarSize)
                .overlay(Circle().strokeBorder(palette.avatarRing, lineWidth: 4))
            VStack(spacing: 4) {
                CardName(data: data, size: 22, color: palette.primaryText, sealColor: palette.accent)
                Text(data.handle).font(.system(size: 15, weight: .medium)).foregroundStyle(palette.secondaryText)
            }
            if let h = data.headline, !h.isEmpty {
                Text(h).font(.system(size: 15)).foregroundStyle(palette.primaryText.opacity(0.85))
                    .multilineTextAlignment(.center).lineLimit(4)
            }
            CardCTA(palette: palette).padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
    }
}

/// The shared borderless editorial layout (logo top-left, Q&A/identity block
/// centred, footer bottom) for the gradient "scenery" templates — Aurora, Ocean,
/// Midnight. Each card supplies only its backdrop; this keeps their content
/// pixel-identical so the family reads as one designed system.
struct CardEditorial: View {
    let data: ShareCardData
    let palette: CardPalette
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            CardChrome.logo(.white)
            Spacer(minLength: 0)
            if data.kind == .post {
                QAConnectorBlock(data: data, palette: palette)
            } else {
                ProfileIdentityBlock(data: data, palette: palette)
            }
            Spacer(minLength: 0)
            CardChrome.footer(data, .white.opacity(0.8))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 46).padding(.horizontal, 32)
    }
}

/// Centred "stage" layout for the portrait templates (Sunset, Spotlight): avatar
/// → name/handle → question + answer (posts) or bio + CTA (profiles). All white,
/// centred, on colour — the card behind it provides the light.
struct CardPortrait: View {
    let data: ShareCardData
    let palette: CardPalette
    var avatarRing: Color = .white.opacity(0.85)
    var body: some View {
        VStack(spacing: 14) {
            CardAvatar(data: data, size: data.kind == .profile ? 108 : 84)
                .overlay(Circle().strokeBorder(avatarRing, lineWidth: 3))
                .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
            VStack(spacing: 4) {
                CardName(data: data, size: data.kind == .profile ? 23 : 18,
                         color: palette.primaryText, sealColor: palette.accent)
                Text(data.handle).font(.system(size: 14, weight: .medium)).foregroundStyle(palette.secondaryText)
            }
            if data.kind == .post {
                VStack(spacing: 10) {
                    if data.hasQuestion {
                        Text(data.question ?? "")
                            .font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.secondaryText).lineLimit(2)
                    }
                    Text(data.headline ?? "")
                        .font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(palette.primaryText)
                        .lineLimit(6).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 2)
            } else {
                if let h = data.headline, !h.isEmpty {
                    Text(h).font(.system(size: 15)).foregroundStyle(palette.primaryText.opacity(0.9))
                        .lineLimit(3).padding(.top, 2)
                }
                CardCTA(palette: palette).padding(.top, 2)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

