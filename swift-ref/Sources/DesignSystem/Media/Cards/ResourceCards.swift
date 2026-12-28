import SwiftUI

/// The card of a film, a song or another attached item.
struct ResourceCard: View {
    let resource: MediaResource

    var body: some View {
        if let link = resource.link {
            Link(destination: link) { card }
                .buttonStyle(.pressable)
        } else {
            card
        }
    }

    @ViewBuilder
    private var card: some View {
        if resource.kind == .film {
            FilmCard(film: resource)
        } else {
            CatalogLabel(title: resource.title, subtitle: resource.subtitle, artwork: resource.image,
                         icon: resource.kind == .song ? .music : .link, opens: resource.link != nil)
        }
    }
}

/// A film over its own scene, as on the web.
private struct FilmCard: View {
    let film: MediaResource

    var body: some View {
        HStack(alignment: .bottom, spacing: OnvoSpacing.md) {
            if film.image != nil {
                RemoteImage(film.image)
                    .frame(width: 58, height: 86)
                    .onvoCorners(OnvoRadius.sm)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: film.title).onvoFont(.headline).lineLimit(2)
                facts
                if let overview = film.overview, !overview.isEmpty {
                    Text(verbatim: overview)
                        .onvoFont(.caption)
                        .foregroundStyle(.white.opacity(0.82))
                        .lineLimit(2)
                        .autoDirection(overview)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(OnvoSpacing.md)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .bottomLeading)
        .background {
            RemoteImage(film.backdrop ?? film.image) { _ in Color(hex: CoverTone.hex(for: film.title)) }
                .overlay(LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.82)], startPoint: .top, endPoint: .bottom))
        }
        .onvoCorners(OnvoRadius.xl)
        .artEdge(OnvoRadius.xl)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var facts: some View {
        if film.score != nil || film.minutes != nil || film.year != nil {
            HStack(spacing: OnvoSpacing.sm) {
                if let score = film.score {
                    HStack(spacing: 3) {
                        Icon(.star, filled: true, size: 13, relativeTo: .caption)
                        Text(verbatim: "\(score)%")
                    }
                    .foregroundStyle(Color(hex: 0xFFAE42))
                }
                if let minutes = film.minutes { Text(tr("media.minutes", ["n": minutes])) }
                if let year = film.year { Text(verbatim: String(year)) }
            }
            .onvoFont(.caption, weight: .semibold)
            .foregroundStyle(.white.opacity(0.88))
        }
    }
}

/// One line for a song or another item from a catalog: picture, title and who made it.
struct CatalogLabel: View {
    let title: String
    let subtitle: String?
    let artwork: String?
    var icon: OnvoIcon = .music
    /// Shows that a tap leaves for the provider.
    var opens = false

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            RemoteImage(artwork) { _ in
                Icon(icon, size: 24)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(OnvoColor.fillPressed)
            }
            .frame(width: 56, height: 56)
            .onvoCorners(OnvoRadius.md)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).onvoFont(.label).foregroundStyle(OnvoColor.text).lineLimit(2)
                if let subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(1)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if opens {
                Icon(.playCircle, filled: true, size: 28)
                    .foregroundStyle(OnvoColor.accent)
            }
        }
        // The corners of picture and card share one center.
        .padding(OnvoRadius.xl - OnvoRadius.md)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
        .accessibilityElement(children: .combine)
    }
}
