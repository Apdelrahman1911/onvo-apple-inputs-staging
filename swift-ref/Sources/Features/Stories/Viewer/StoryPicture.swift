import SwiftUI

/// Which picture a story shows.
struct StoryPicture: Equatable {
    /// Nil for a story without one. The server sends the face of a guest then, which is no picture.
    let address: String?
    /// Art of a game has room around it that may be cut. A photo is shown whole.
    let isArt: Bool

    init(_ story: Story, game: Game?, guestAvatar: String?) {
        isArt = story.game != nil
        if story.hasPicture(guestAvatar: guestAvatar) {
            address = story.imageUrl
        } else if let ref = story.game {
            let images = game?.images ?? []
            address = (images.indices.contains(ref.shot) ? images[ref.shot] : images.first) ?? ref.image
        } else {
            address = nil
        }
    }

    /// Fills the card when little is lost, or when it is art.
    func fills(_ size: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return true }
        return isArt || abs(size.width / size.height / (9 / 16) - 1) <= 0.12
    }
}

/// The picture of a story, or its background when there is none.
struct StoryArtwork: View {
    let picture: StoryPicture
    let size: CGSize
    /// The picture can be seen, or there is none.
    let onReady: () -> Void
    /// It could not be loaded. The card says so, above everything that takes taps.
    let onFailure: () -> Void
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ImageLoading(url: MediaURL.resolve(picture.address), target: ImageTarget(size: size, scale: displayScale)) { phase in
            switch phase {
            case .loaded(let image):
                StoryPhoto(image: image, fills: picture.fills(image.size)).transition(.opacity).onAppear(perform: onReady)
            case .loading:
                StoryGradient(.ink).overlay { ProgressView().tint(.white) }
            case .missing:
                StoryGradient(.ink).onAppear {
                    if picture.address == nil { onReady() } else { onFailure() }
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }
}

/// A photo that fills the card, or the whole of it as a card that floats on its own colors.
struct StoryPhoto: View {
    let image: UIImage
    let fills: Bool
    @State private var glow: UIImage?

    var body: some View {
        GeometryReader { proxy in
            if fills {
                Image(uiImage: image).resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height).clipped()
            } else {
                let place = StoryFrameShape.place(of: image.size, in: proxy.size)
                ZStack {
                    Color.black
                    if let glow { Image(uiImage: glow).resizable().transition(.opacity) }
                    Image(uiImage: image).resizable()
                        .frame(width: place.width, height: place.height)
                        .clipShape(RoundedRectangle.onvo(StoryFrameShape.radius(in: proxy.size)))
                        .shadow(color: .black.opacity(0.4), radius: 22, y: 8)
                        .position(x: place.midX, y: place.midY)
                }
                .animation(OnvoMotion.fade, value: glow == nil)
                .task(id: ObjectIdentifier(image)) {
                    let image = image
                    glow = await Task.detached(priority: .userInitiated) { StoryGlow.image(of: image) }.value
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A background of a story: light from its corners over a deep color.
struct StoryGradient: View {
    private let background: StoryBackground

    init(_ background: StoryBackground) { self.background = background }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(stops: background.stops.map { .init(color: Color(hex: $0.hex), location: $0.position) },
                               startPoint: .top, endPoint: .bottom)
                ForEach(Array(background.lights.enumerated()), id: \.offset) { _, light in
                    RadialGradient(colors: [Color(hex: light.hex, alpha: light.strength), Color(hex: light.hex, alpha: 0)],
                                   center: UnitPoint(x: light.x, y: light.y), startRadius: 0, endRadius: light.radius * proxy.size.width)
                }
            }
        }
        // Light falls from the same side in every language.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
