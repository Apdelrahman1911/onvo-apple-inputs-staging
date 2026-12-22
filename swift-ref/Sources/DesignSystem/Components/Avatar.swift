import SwiftUI

/// Circular avatar with async image loading. The fallback for missing / failed
/// images is a neutral person glyph — matches the server-side `GUEST_AVATAR_URL`
/// treatment so the whole product renders the same "no avatar" affordance
/// instead of a garish letter-on-purple-gradient card. Anonymous ONVO Guest
/// senders get a distinct theater-masks glyph (so viewers can still tell an
/// anon question apart from a real user who just hasn't uploaded a photo).
struct Avatar: View {
    let url: String?
    let name: String
    var size: CGFloat = 40
    var isGuest: Bool = false
    /// Optional URL tried if `url` fails to load — pass a high-res `*_large`
    /// variant as `url` and the original here, so a missing variant falls back to
    /// the real photo instead of dropping to the placeholder glyph.
    var fallbackURL: String? = nil
    @State private var useFallback = false

    var body: some View {
        Group {
            if isGuest {
                guestGlyph
            } else if let url = resolvedURL {
                CachedAsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        // The primary (e.g. a *_large variant) can 404 — retry
                        // the fallback URL once before giving up to the glyph.
                        if fallbackURL != nil, !useFallback {
                            Color(.secondarySystemFill).onAppear { useFallback = true }
                        } else {
                            placeholderGlyph
                        }
                    case .empty:
                        Color(.secondarySystemFill)   // clean skeleton fill, no spinner
                    @unknown default:
                        placeholderGlyph
                    }
                }
            } else {
                placeholderGlyph
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.primary.opacity(0.06)))
    }

    private var resolvedURL: URL? {
        let raw = useFallback ? fallbackURL : url
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasPrefix("http") { return URL(string: raw) }
        return URL(string: raw, relativeTo: OnvoConfig.webBaseURL)
    }

    /// Placeholder for a REAL user with no avatar / failed load. Neutral fill
    /// + person silhouette — visually the same weight as a real photo so the
    /// row layout never jumps between "photo" and "gradient with letter".
    private var placeholderGlyph: some View {
        ZStack {
            Color(.tertiarySystemFill)
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(.tertiary, .quaternary)
                .frame(width: size, height: size)
        }
    }

    /// Guest glyph — reserved for anonymous ONVO Guest senders (not for real
    /// users missing an avatar). Distinct from `placeholderGlyph` so viewers
    /// can tell "anon question" apart from "user without photo."
    private var guestGlyph: some View {
        ZStack {
            Circle().fill(Color(.tertiarySystemFill))
            Image(systemName: "theatermasks.fill")
                .font(.system(size: size * 0.42))
                .foregroundStyle(.secondary)
        }
    }
}
