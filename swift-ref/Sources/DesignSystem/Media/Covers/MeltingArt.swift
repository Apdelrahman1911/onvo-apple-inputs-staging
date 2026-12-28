import SwiftUI

/// Art that melts into its own blurred colors towards the bottom, where white words stand.
/// Fills the space it is given.
struct MeltingArt: View {
    /// The shape of a room, width by height.
    static let tall: CGFloat = 0.74
    static let wide: CGFloat = 1.36

    private let address: String?
    private let title: String
    private let aspect: CGFloat
    /// Where it starts to melt, from the top.
    private let start: CGFloat
    @State private var made: UIImage?
    @Environment(\.accessibilityReduceTransparency) private var isPlain

    /// - Parameters:
    ///   - title: the name of the game, for its own colors when there is no art.
    ///   - aspect: the shape of the space it fills.
    init(_ address: String?, title: String, aspect: CGFloat, start: CGFloat = 0.4) {
        self.address = address
        self.title = title
        self.aspect = aspect
        self.start = start
    }

    private var request: MeltedColors.Request? {
        guard !isPlain, let url = MediaURL.resolve(address) else { return nil }
        return MeltedColors.Request(url: url, aspect: aspect, start: start)
    }

    var body: some View {
        // A card that comes back has its colors at once.
        let colors = request.flatMap(MeltedColors.known) ?? (request == nil ? nil : made)
        ZStack {
            art
            if let colors {
                Image(uiImage: colors).resizable().interpolation(.high).accessibilityIgnoresInvertColors().transition(.opacity)
            } else {
                shade.transition(.opacity)
            }
        }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: request) {
            guard let request, MeltedColors.known(request) == nil else { return }
            let colors = await MeltedColors.make(request)
            guard !Task.isCancelled else { return }
            withOnvoAnimation(OnvoMotion.fade) { made = colors }
        }
    }

    private var art: some View {
        Color.clear.overlay { RemoteImage(address) { CoverPlaceholder(title: title, showsInitial: $0 == .missing) } }
    }

    /// Until the colors are there, and without them. Words have to be readable at any time.
    private var shade: some View {
        LinearGradient(stops: [.init(color: .black.opacity(0), location: start),
                               .init(color: .black.opacity(isPlain ? 0.8 : MeltedColors.shade), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}
