import SwiftUI

extension View {
    /// Shows pictures full screen while `request` is set.
    ///
    ///     @Namespace private var pictures
    ///     @State private var viewer: MediaViewerRequest?
    ///
    ///     thumbnail
    ///         .mediaViewerSource(item.id, in: pictures)
    ///         .onTapGesture { viewer = MediaViewerRequest(items, start: item.id) }
    ///     page
    ///         .mediaViewer($viewer, from: pictures)
    ///
    /// - Parameter namespace: where the thumbnails are. From iOS 18 on the picture grows out
    ///   of its thumbnail; without a namespace, and on iOS 17, the viewer fades in.
    func mediaViewer(_ request: Binding<MediaViewerRequest?>, from namespace: Namespace.ID? = nil) -> some View {
        modifier(MediaViewerPresenter(request: request, namespace: namespace))
    }

    /// Marks the thumbnail that a picture of the viewer grows out of.
    @ViewBuilder
    func mediaViewerSource(_ id: MediaItem.ID, in namespace: Namespace.ID) -> some View {
        if #available(iOS 18.0, *) {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}

private struct MediaViewerPresenter: ViewModifier {
    @Binding var request: MediaViewerRequest?
    let namespace: Namespace.ID?
    /// Follows `request`, with or without the system's animation.
    @State private var shown: MediaViewerRequest?

    private var zoomSource: Namespace.ID? {
        if #available(iOS 18.0, *) { namespace } else { nil }
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: $shown, onDismiss: { request = nil }) { request in
                MediaViewer(request.items, start: request.start, zoomSource: zoomSource) { show(nil) }
            }
            .onChange(of: request?.id, initial: true) { show(request) }
    }

    private func show(_ new: MediaViewerRequest?) {
        guard new?.id != shown?.id else { return }
        var transaction = Transaction()
        // The system would slide the cover up. The viewer fades by itself instead.
        transaction.disablesAnimations = zoomSource == nil
        withTransaction(transaction) { shown = new }
    }
}
