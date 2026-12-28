import SwiftUI

/// The pictures of a post or a game, arranged like on the web: one alone, two side by side,
/// and from three on a large one over two small ones. More are counted on the last tile.
/// A tap opens the viewer at that picture.
struct MediaGrid: View {
    private let items: [MediaItem]
    private let maxHeight: CGFloat
    @Namespace private var pictures
    @State private var viewer: MediaViewerRequest?

    /// - Parameter maxHeight: of a single picture. A photo has no known shape before it is
    ///   loaded, and a feed must not move when it arrives.
    init(_ items: [MediaItem], maxHeight: CGFloat = 360) {
        self.items = items
        self.maxHeight = maxHeight
    }

    private let gap: CGFloat = 6

    var body: some View {
        content
            .onvoCorners(OnvoRadius.xl)
            .mediaViewer($viewer, from: pictures)
    }

    @ViewBuilder
    private var content: some View {
        switch items.count {
        case 0:
            EmptyView()
        case 1:
            tile(items[0], radius: OnvoRadius.xl).frame(height: maxHeight)
        case 2:
            row(items[...], ratio: 0.9)
        default:
            VStack(spacing: gap) {
                tile(items[0]).aspectRatio(16 / 9, contentMode: .fit)
                row(items[1...2], ratio: 16 / 9)
            }
        }
    }

    private func row(_ items: ArraySlice<MediaItem>, ratio: CGFloat) -> some View {
        HStack(spacing: gap) {
            ForEach(items) { tile($0).aspectRatio(ratio, contentMode: .fit) }
        }
    }

    private func tile(_ item: MediaItem, radius: CGFloat = OnvoRadius.sm) -> some View {
        Button {
            viewer = MediaViewerRequest(items, start: item.id)
        } label: {
            RemoteImage(item.address) { MissingPicture(absence: $0) }
                .overlay(alignment: .bottomTrailing) {
                    if standsForMore(item) { counter }
                }
                .onvoCorners(radius)
                .artEdge(radius)
        }
        .buttonStyle(.pressable)
        .mediaViewerSource(item.id, in: pictures)
        .accessibilityLabel(item.label ?? tr("media.photo"))
        .accessibilityValue(standsForMore(item) ? tr("media.photos", count: items.count) : "")
        .accessibilityHint(tr("media.openHint"))
        .accessibilityAddTraits(.isImage)
    }

    /// Whether this is the last tile, with more pictures behind it.
    private func standsForMore(_ item: MediaItem) -> Bool {
        items.count > 3 && item.id == items[2].id
    }

    private var counter: some View {
        HStack(spacing: 5) {
            Icon(.image, size: 15, relativeTo: .caption)
            Text(tr("media.photos", count: items.count)).onvoLabelFont(.caption, weight: .semibold)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(.black.opacity(0.62), in: Capsule())
        .padding(OnvoSpacing.sm)
    }
}

/// A picture that is not there keeps its place, with a small mark once it is clear that it
/// will not come.
struct MissingPicture: View {
    let absence: ImageAbsence

    var body: some View {
        NeutralPlaceholder().overlay {
            if absence == .missing {
                Icon(.image, size: 26).foregroundStyle(OnvoColor.textTertiary)
            }
        }
    }
}
