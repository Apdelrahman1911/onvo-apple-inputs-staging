import SwiftUI

/// Pictures full screen: swipe between them, pinch or double-tap to zoom, drag down to close,
/// share, and save to Photos. Present it with `mediaViewer(_:from:)`.
///
/// There are two ways to close by dragging. When the picture grew out of a thumbnail, the
/// system's transition follows the finger back into it. Otherwise the viewer does it itself.
struct MediaViewer: View {
    private let items: [MediaItem]
    private let zoomSource: Namespace.ID?
    private let onClose: () -> Void
    @State private var current: MediaItem.ID?
    @State private var showsControls = true
    @State private var isOpen: Bool
    @State private var drag = CGSize.zero
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.layoutDirection) private var layoutDirection

    init(_ items: [MediaItem], start: MediaItem.ID, zoomSource: Namespace.ID? = nil, onClose: @escaping () -> Void) {
        self.items = items
        self.zoomSource = zoomSource
        self.onClose = onClose
        _current = State(initialValue: start)
        _isOpen = State(initialValue: zoomSource != nil)
    }

    private var index: Int { items.firstIndex { $0.id == current } ?? 0 }
    /// How far the picture was dragged towards closing, from 0 to 1.
    private var dragProgress: Double { min(max(Double(drag.height), 0) / 320, 1) }

    var body: some View {
        ZStack {
            Color.black
                .opacity(1 - dragProgress * 0.9)
                .ignoresSafeArea()
            pager
                .environment(\.layoutDirection, layoutDirection)
                .scaleEffect(CGFloat(1 - dragProgress * 0.22))
                .offset(drag)
                // The finger is measured from the left in every language; the pages keep theirs.
                .environment(\.layoutDirection, .leftToRight)
            if showsControls || isVoiceOverOn {
                MediaViewerControls(item: items[index], position: index + 1, count: items.count, close: close)
                    .opacity(1 - dragProgress * 2)
                    .transition(.opacity)
            }
        }
        .opacity(isOpen ? 1 : 0)
        .environment(\.colorScheme, .dark)
        .statusBarHidden(!showsControls)
        .persistentSystemOverlays(showsControls ? .automatic : .hidden)
        .presentationBackground(zoomSource == nil ? Color.clear : Color.black)
        .modifier(ZoomFromSource(id: current ?? "", namespace: zoomSource))
        .accessibilityAction(.escape, close)
        .task(id: current) { await prefetchNeighbours() }
        .onAppear {
            guard !isOpen else { return }
            withAnimation(OnvoMotion.fade) { isOpen = true }
        }
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    MediaPage(item: item, allowsDrag: zoomSource == nil, onTap: toggleControls, onDrag: follow)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .accessibilityElement()
                        .accessibilityLabel(item.label ?? tr("media.photo"))
                        .accessibilityValue(items.count > 1 ? tr("media.position", ["n": index + 1, "total": items.count]) : "")
                        .accessibilityAddTraits(.isImage)
                        .accessibilityAdjustableAction { turn($0 == .increment ? 1 : -1) }
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $current)
        .scrollIndicators(.hidden)
        .ignoresSafeArea()
    }

    private func toggleControls() {
        withAnimation(OnvoMotion.fade) { showsControls.toggle() }
    }

    private func turn(_ step: Int) {
        let next = index + step
        guard items.indices.contains(next) else { return }
        withOnvoAnimation { current = items[next].id }
    }

    private func follow(_ phase: MediaDrag) {
        switch phase {
        case .moved(let translation):
            drag = translation
        case .ended(let speed) where drag.height > 110 || speed > 900:
            close()
        case .ended:
            withOnvoAnimation(OnvoMotion.control) { drag = .zero }
        }
    }

    private func close() {
        guard zoomSource == nil else { return onClose() }
        // A second tap would end the animation at once.
        guard isOpen else { return }
        withAnimation(OnvoMotion.fade) {
            isOpen = false
            // Lets a dragged picture go on in the direction of the finger.
            drag.width *= 1.6
            drag.height *= 1.6
        } completion: {
            onClose()
        }
    }

    /// The pages next to this one, so a swipe already shows a sharp picture.
    private func prefetchNeighbours() async {
        let neighbours = [index + 1, index - 1].filter(items.indices.contains).compactMap { MediaURL.resolve(items[$0].address) }
        await ImagePipeline.shared.prefetch(neighbours.map { ImageRequest(url: $0, target: .detail) })
    }
}

private struct MediaPage: View {
    let item: MediaItem
    let allowsDrag: Bool
    let onTap: () -> Void
    let onDrag: (MediaDrag) -> Void

    var body: some View {
        ImageLoading(url: MediaURL.resolve(item.address), target: .detail) { phase in
            switch phase {
            case .loaded(let image):
                ZoomableImage(image: image, allowsDrag: allowsDrag, onTap: onTap, onDrag: onDrag)
            case .loading:
                waiting { ProgressView().tint(.white) }
            case .missing:
                waiting {
                    VStack(spacing: OnvoSpacing.md) {
                        Icon(.image, size: 36)
                        Text(tr("media.unavailable")).onvoFont(.callout)
                    }
                    .foregroundStyle(OnvoColor.textSecondary)
                }
            }
        }
    }

    private func waiting(@ViewBuilder content: () -> some View) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
    }
}

private struct ZoomFromSource: ViewModifier {
    let id: MediaItem.ID
    let namespace: Namespace.ID?

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *), let namespace {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}
