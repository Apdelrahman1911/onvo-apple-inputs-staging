import SwiftUI
import UIKit

/// Share sheet for a POST or a PROFILE. Two ways to share, picked at the top:
///   • **Link** (default) — a Twitter-style unfurl card (avatar + snippet +
///     domain) handed to X / WhatsApp / Reddit / etc. or copied. A promo below
///     nudges toward the card flow.
///   • **Card** — a rendered image card (story format) pushed to Instagram
///     Stories, Snapchat, Photos, or the system share sheet.
struct ShareSheet: View {
    enum Kind { case post, profile }
    enum Mode: String, CaseIterable, Identifiable { case card, link; var id: String { rawValue } }

    let url: URL
    var kind: Kind = .post
    var text: String = ""           // post snippet, or "@username" for a profile
    var avatarUrl: String? = nil
    var displayName: String? = nil
    var username: String? = nil     // card byline (falls back to stripping `text`)
    var verified: Bool = false
    var bodyText: String? = nil     // answer body / profile bio for the card
    var question: String? = nil     // anon question for a Q&A card

    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @State private var mode: Mode = .link
    @State private var template: ShareCardTemplate = .initial
    @State private var avatarImage: UIImage?
    @State private var guestAvatarImage: UIImage?
    @State private var cardImage: UIImage?
    @State private var copied = false
    @State private var saved = false
    @State private var showPremium = false

    /// A premium template can be previewed by anyone but only shared with Plus.
    private var cardLocked: Bool { template.isPremium && !plusActive }

    /// The text handed to link/social targets — for posts, the web's
    /// `question → answer` format (not just the question); for profiles, "@handle".
    private var linkShareText: String {
        kind == .profile ? text
            : PostShare.text(question: question, answer: bodyText ?? text, urlLength: url.absoluteString.count)
    }

    private var plusActive: Bool { model.status?.user.plusActive ?? false }
    private var resolvedUsername: String {
        username ?? text.replacingOccurrences(of: "@", with: "")
    }
    private var data: ShareCardData {
        ShareCardData(kind: kind == .profile ? .profile : .post,
                      displayName: displayName ?? resolvedUsername,
                      username: resolvedUsername,
                      verified: verified,
                      avatar: avatarImage,
                      guestAvatar: guestAvatarImage,
                      headline: bodyText ?? (kind == .post ? nil : text),
                      question: question)
    }
    private var cardView: ShareCardView { ShareCardView(template: template, data: data) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: OnvoSpacing.lg) {
                    modePicker
                    if mode == .card { cardSection } else { linkSection }
                }
                .padding(.vertical, OnvoSpacing.lg)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(kind == .profile ? tr("share.profileTitle") : tr("share.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(tr("common.done")) { dismiss() } } }
        }
        .presentationDetents([.large])
        .sheet(isPresented: $showPremium) { PremiumSheet() }
        // Re-renders the export image whenever the template changes; loads the
        // author + guest avatars once on first appearance so the card shows real
        // photos (the ONVO Guest image comes from the post, not a stand-in icon).
        .task(id: template) {
            if avatarImage == nil { avatarImage = await Self.loadImage(avatarUrl) }
            if guestAvatarImage == nil, kind == .post {
                guestAvatarImage = await Self.loadImage(model.status?.guestAvatarUrl)
            }
            cardImage = CardShare.render(cardView)
        }
    }

    private var modePicker: some View {
        Picker("", selection: $mode) {
            Text(tr("share.asCard")).tag(Mode.card)
            Text(tr("share.asLink")).tag(Mode.link)
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, OnvoSpacing.lg)
    }

    // MARK: Card

    private var cardSection: some View {
        VStack(spacing: OnvoSpacing.lg) {
            cardPreview
            templatePicker
            HStack(spacing: OnvoSpacing.md) {
                cardAction("share.instagramStory", asset: "social_ig", color: SocialBrand.color(.ig)) { img in
                    if !CardShare.toInstagramStory(img) {
                        ToastCenter.shared.error(tr("share.notInstalled", ["app": "Instagram"]))
                    }
                }
                cardAction("share.snapchat", asset: "social_sn", color: SocialBrand.color(.sn)) { img in
                    // Direct Creative Kit share when the SDK + client id are present;
                    // otherwise the system share sheet (Snapchat appears there if installed).
                    if !CardShare.toSnapchat(img) { CardShare.presentImageShare(img) }
                }
                cardAction("share.x", asset: "social_tw", color: SocialBrand.color(.tw)) { img in
                    CardShare.presentImageShare(img)   // X accepts the card as an image
                }
                cardAction("share.saveImage", systemImage: "arrow.down.to.line", color: .secondary) { img in
                    CardShare.saveToPhotos(img); saved = true
                    ToastCenter.shared.success(tr("share.savedImage"))
                }
                cardAction("share.shareImage", systemImage: "ellipsis", color: .secondary) { img in
                    CardShare.presentImageShare(img)
                }
            }
            .padding(.horizontal, OnvoSpacing.lg)
        }
    }

    /// Live, WYSIWYG preview of the exact card that gets shared.
    private var cardPreview: some View {
        let scale: CGFloat = 0.5
        return cardView
            .frame(width: ShareCardView.size.width, height: ShareCardView.size.height)
            .scaleEffect(scale)
            .frame(width: ShareCardView.size.width * scale, height: ShareCardView.size.height * scale)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.black.opacity(0.06)))
            .shadow(color: .black.opacity(0.22), radius: 18, y: 8)
            .animation(.easeInOut(duration: 0.2), value: template)
    }

    /// Horizontal picker of card styles. The first is free; the rest are an onvo
    /// Plus perk and show a lock until the user is subscribed.
    private var templatePicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: OnvoSpacing.md) {
                ForEach(ShareCardTemplate.allCases) { t in templateThumb(t) }
            }
            .padding(.horizontal, OnvoSpacing.lg)
        }
    }

    private func templateThumb(_ t: ShareCardTemplate) -> some View {
        let w: CGFloat = 58
        let s = w / ShareCardView.size.width
        let locked = t.isPremium && !plusActive
        let selected = template == t
        // Anyone can select/preview any style; premium ones carry a small Plus
        // lock hint and are gated only at share time.
        return Button { template = t } label: {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    ShareCardView(template: t, data: data)
                        .frame(width: ShareCardView.size.width, height: ShareCardView.size.height)
                        .scaleEffect(s)
                        .frame(width: w, height: w * ShareCardView.size.height / ShareCardView.size.width)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 8, weight: .bold)).foregroundStyle(.white)
                            .padding(4).background(OnvoColor.brand, in: Circle())
                            .overlay(Circle().strokeBorder(Color(.systemBackground), lineWidth: 1.5))
                            .padding(4)
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(selected ? OnvoColor.brand : .clear, lineWidth: 2.5))
                Text(t.title).font(.caption2.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? OnvoColor.brand : .secondary)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private func cardAction(_ key: String, asset: String? = nil, systemImage: String? = nil,
                                         color: Color, action: @escaping (UIImage) -> Void) -> some View {
        Button {
            guard let cardImage else { return }
            // A premium style can be previewed by anyone, but sharing it opens the
            // onvo Plus paywall until the user subscribes.
            if cardLocked { showPremium = true; return }
            action(cardImage)
        } label: {
            VStack(spacing: 7) {
                Group {
                    if let asset {
                        Image(asset).renderingMode(.template).resizable().scaledToFit()
                            .frame(width: 22, height: 22).foregroundStyle(.white)
                    } else if let systemImage {
                        Image(systemName: systemImage).font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 50, height: 50)
                .background(color, in: Circle())
                Text(tr(key)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(cardImage == nil)
        .opacity(cardImage == nil ? 0.5 : 1)
    }

    // MARK: Link

    private struct Target: Identifiable {
        let id = UUID(); let name: String; let asset: String
        let color: Color; let make: (URL, String) -> URL?
    }
    private let targets: [Target] = [
        .init(name: "X", asset: "social_tw", color: SocialBrand.color(.tw)) { u, t in URL(string: "https://twitter.com/intent/tweet?url=\(shareEnc(u.absoluteString))&text=\(shareEnc(t))") },
        .init(name: "WhatsApp", asset: "social_wa", color: SocialBrand.color(.wa)) { u, t in URL(string: "https://wa.me/?text=\(shareEnc(t + " " + u.absoluteString))") },
        .init(name: "Facebook", asset: "social_fb", color: SocialBrand.color(.fb)) { u, _ in URL(string: "https://www.facebook.com/sharer/sharer.php?u=\(shareEnc(u.absoluteString))") },
        .init(name: "Reddit", asset: "social_rd", color: SocialBrand.color(.rd)) { u, t in URL(string: "https://www.reddit.com/submit?url=\(shareEnc(u.absoluteString))&title=\(shareEnc(t))") },
        .init(name: "LinkedIn", asset: "social_ln", color: SocialBrand.color(.ln)) { u, _ in URL(string: "https://www.linkedin.com/sharing/share-offsite/?url=\(shareEnc(u.absoluteString))") },
    ]

    private var linkSection: some View {
        VStack(spacing: OnvoSpacing.lg) {
            linkPreview
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: OnvoSpacing.lg) {
                    ForEach(targets) { target in
                        linkCircle(name: target.name, asset: target.asset, color: target.color) {
                            if let dest = target.make(url, linkShareText) { openURL(dest) }
                        }
                    }
                    // Copy + More live in the same circular row as the socials.
                    linkCircle(name: copied ? tr("share.copied") : tr("share.copyLink"),
                               systemImage: copied ? "checkmark" : "link",
                               color: Color(.systemGray)) {
                        UIPasteboard.general.string = url.absoluteString
                        copied = true
                    }
                    ShareLink(item: url) {
                        circleLabel(name: tr("share.more"), systemImage: "ellipsis", color: Color(.systemGray))
                    }
                    .buttonStyle(PressableButtonStyle())
                }
                .padding(.horizontal, OnvoSpacing.lg)
            }

            Divider().padding(.horizontal, OnvoSpacing.lg)
            cardPromo
        }
    }

    /// Simple link preview: a square thumbnail of the sender on the left and the
    /// name + full question → answer text on the right, the way an OG unfurl reads.
    private var linkPreview: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            linkThumb
            VStack(alignment: .leading, spacing: 3) {
                Text(displayName ?? resolvedUsername)
                    .font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(linkShareText.isEmpty ? url.absoluteString : linkShareText)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(OnvoSpacing.md)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
        .padding(.horizontal, OnvoSpacing.lg)
    }

    /// Square (rounded) thumbnail of the sender's photo for the link preview.
    /// Uses the eagerly-loaded card image when ready, otherwise streams it
    /// straight from the avatar URL so the real photo always shows.
    private var linkThumb: some View {
        Group {
            if let avatarImage {
                Image(uiImage: avatarImage).resizable().scaledToFill()
            } else if let u = resolvedAvatarURL {
                CachedAsyncImage(url: u) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFill()
                    default: thumbPlaceholder
                    }
                }
            } else {
                thumbPlaceholder
            }
        }
        .frame(width: 46, height: 46)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.06)))
    }

    private var thumbPlaceholder: some View {
        ZStack {
            Color(.tertiarySystemFill)
            Image(systemName: "person.fill").foregroundStyle(.secondary)
        }
    }

    private var resolvedAvatarURL: URL? {
        guard let raw = avatarUrl, !raw.isEmpty else { return nil }
        return raw.hasPrefix("http") ? URL(string: raw) : URL(string: raw, relativeTo: OnvoConfig.webBaseURL)
    }

    /// A circular share target (used for the socials, Copy and More).
    private func circleLabel(name: String, asset: String? = nil, systemImage: String? = nil, color: Color) -> some View {
        VStack(spacing: 7) {
            Group {
                if let asset {
                    Image(asset).renderingMode(.template).resizable().scaledToFit()
                        .frame(width: 24, height: 24).foregroundStyle(.white)
                } else if let systemImage {
                    Image(systemName: systemImage).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                }
            }
            .frame(width: 54, height: 54).background(color, in: Circle())
            Text(name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private func linkCircle(name: String, asset: String? = nil, systemImage: String? = nil,
                            color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { circleLabel(name: name, asset: asset, systemImage: systemImage, color: color) }
            .buttonStyle(PressableButtonStyle())
    }
    /// Nudge toward the story-card flow — a lot of people default to link sharing
    /// but the visual card is the standout format for Instagram / Snapchat. Tapping
    /// this flips the picker back to the card tab so they can browse the styles.
    private var cardPromo: some View {
        Button { withAnimation(.snappy) { mode = .card } } label: {
            HStack(spacing: OnvoSpacing.md) {
                Image(systemName: "sparkles")
                    .font(.system(size: 19, weight: .semibold)).foregroundStyle(OnvoColor.brand)
                    .frame(width: 44, height: 44)
                    .background(OnvoColor.brand.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("share.tryCardTitle"))
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(tr("share.tryCardSub"))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                HStack(spacing: -8) {
                    brandDot(.ig)
                    brandDot(.sn)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold)).foregroundStyle(Color(.tertiaryLabel))
            }
            .padding(.vertical, OnvoSpacing.sm)
            .padding(.horizontal, OnvoSpacing.md)
            .frame(maxWidth: .infinity)
            .background(OnvoColor.brand.opacity(0.07), in: RoundedRectangle(cornerRadius: OnvoRadius.lg, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .padding(.horizontal, OnvoSpacing.lg)
    }

    private func brandDot(_ type: LinkType) -> some View {
        Image(SocialBrand.asset(type)).renderingMode(.template).resizable().scaledToFit()
            .frame(width: 14, height: 14).foregroundStyle(.white)
            .frame(width: 26, height: 26).background(SocialBrand.color(type), in: Circle())
            .overlay(Circle().strokeBorder(Color(.systemGroupedBackground), lineWidth: 1.5))
    }

    // MARK: Avatar load (so the rendered card shows real photos)

    private static func loadImage(_ raw: String?) async -> UIImage? {
        guard let raw, !raw.isEmpty else { return nil }
        let resolved = raw.hasPrefix("http") ? URL(string: raw) : URL(string: raw, relativeTo: OnvoConfig.webBaseURL)
        guard let resolved else { return nil }
        guard let (data, _) = try? await URLSession.shared.data(from: resolved) else { return nil }
        return UIImage(data: data)
    }
}

private func shareEnc(_ s: String) -> String {
    s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s
}
