import SwiftUI

/// What a list says when it has nothing to show: a picture, one line, a hint and a way on.
///
///     EmptyState(art: .inbox, title: tr("inbox.empty"), message: tr("inbox.empty.hint")) {
///         OnvoButton(tr("inbox.share"), icon: .share) { … }
///     }
struct EmptyState<Action: View>: View {
    private enum Picture {
        case art(EmptyArt)
        case icon(OnvoIcon)
        case none
    }

    private let picture: Picture
    private let title: String
    private let message: String?
    private let action: Action
    @Environment(\.dynamicTypeSize) private var typeSize

    init(art: EmptyArt? = nil, title: String, message: String? = nil, @ViewBuilder action: () -> Action) {
        picture = art.map(Picture.art) ?? .none
        self.title = title
        self.message = message
        self.action = action()
    }

    /// The quieter form with an icon, for a section inside a page.
    init(icon: OnvoIcon, title: String, message: String? = nil, @ViewBuilder action: () -> Action) {
        picture = .icon(icon)
        self.title = title
        self.message = message
        self.action = action()
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.lg) {
            // At the largest text sizes the words need the room more than the picture.
            if !typeSize.isAccessibilitySize { image }
            VStack(spacing: 6) {
                Text(title)
                    .onvoFont(.title2)
                    .foregroundStyle(OnvoColor.text)
                    .accessibilityAddTraits(.isHeader)
                if let message, !message.isEmpty {
                    Text(message).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            action
        }
        .frame(maxWidth: 340)
        .padding(.horizontal, OnvoSpacing.xl)
        .padding(.vertical, OnvoSpacing.xxl)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var image: some View {
        switch picture {
        case .art(let art):
            EmptyArtView(art: art)
        case .icon(let icon):
            Icon(icon, size: 26)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.text)
                .frame(width: 60, height: 60)
                .background(OnvoColor.fill, in: Circle())
                .accessibilityHidden(true)
        case .none:
            EmptyView()
        }
    }
}

extension EmptyState where Action == EmptyView {
    init(art: EmptyArt? = nil, title: String, message: String? = nil) {
        self.init(art: art, title: title, message: message) { EmptyView() }
    }

    init(icon: OnvoIcon, title: String, message: String? = nil) {
        self.init(icon: icon, title: title, message: message) { EmptyView() }
    }
}
