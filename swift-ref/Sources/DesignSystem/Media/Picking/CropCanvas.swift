import SwiftUI
import UIKit

/// The picture under the crop frame. A scroll view moves and zooms it, and keeps the frame
/// covered at all times.
struct CropCanvas: UIViewRepresentable {
    let image: UIImage
    let geometry: CropGeometry
    let controller: CropController
    /// Where it was the last time, in shares of the picture. Nil is the middle.
    var part: CGRect?

    func makeUIView(context: Context) -> CropScrollView {
        let view = CropScrollView()
        controller.canvas = view
        return view
    }

    func updateUIView(_ view: CropScrollView, context: Context) {
        view.onMove = { [weak controller, weak view] isMoving in
            controller?.isMoving = isMoving
            if !isMoving, let part = view?.shownPart { controller?.onFrame?(part) }
        }
        view.show(image, in: geometry, part: part)
    }
}

/// Lets the buttons of the crop screen reach the picture.
@MainActor @Observable
final class CropController {
    fileprivate(set) var isMoving = false
    @ObservationIgnored fileprivate weak var canvas: CropScrollView?
    /// The part in the frame after somebody has moved the picture, in shares of it.
    @ObservationIgnored var onFrame: ((CGRect) -> Void)?

    /// Tells the frame now, also while the picture still glides. Before it is used or another one comes.
    func settle() {
        guard isMoving, let part = canvas?.shownPart else { return }
        onFrame?(part)
    }

    /// The part inside the frame, `width` pixels wide.
    func crop(width: CGFloat) -> UIImage? { canvas?.crop(width: width) }

    func zoom(by factor: CGFloat) {
        guard let canvas else { return }
        canvas.setZoomScale(canvas.zoomScale * factor, animated: true)
    }
}

final class CropScrollView: UIScrollView, UIScrollViewDelegate {
    var onMove: (Bool) -> Void = { _ in }
    private let imageView = UIImageView()
    private var geometry: CropGeometry?
    /// Setting the zoom reports an end, too, but nobody has moved anything.
    private var isPlacing = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        alwaysBounceVertical = true
        alwaysBounceHorizontal = true
        decelerationRate = .fast
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ image: UIImage, in geometry: CropGeometry, part: CGRect?) {
        guard imageView.image !== image || self.geometry != geometry else { return }
        isPlacing = true
        defer { isPlacing = false }
        self.geometry = geometry
        let zoom = geometry.coveringZoom(for: image.size)
        // The old zoom must not distort the new frame.
        minimumZoomScale = 1
        maximumZoomScale = 1
        zoomScale = 1
        imageView.image = image
        imageView.frame = CGRect(origin: .zero, size: image.size)
        contentSize = image.size
        minimumZoomScale = zoom
        maximumZoomScale = zoom * 5
        zoomScale = zoom

        // This runs before the view has a size. The insets come from the geometry, so they are
        // already right when it gets one and the picture stays in the middle.
        let margins = geometry.margins
        contentInset = UIEdgeInsets(top: margins.top, left: margins.side, bottom: margins.bottom, right: margins.side)
        if let part {
            let place = geometry.placement(of: part, in: image.size)
            zoomScale = min(place.zoom, maximumZoomScale)
            // Without an animation this also stops a picture that still glides.
            setContentOffset(place.offset, animated: false)
        } else {
            setContentOffset(geometry.centeredOffset(for: contentSize), animated: false)
        }
    }

    /// What is in the frame, in shares of the picture.
    var shownPart: CGRect? {
        guard !isPlacing, let size = imageView.image?.size, size.width > 0, size.height > 0, let geometry else { return nil }
        let part = geometry.keptPart(of: size, offset: contentOffset, zoom: zoomScale)
        return CGRect(x: part.minX / size.width, y: part.minY / size.height,
                      width: part.width / size.width, height: part.height / size.height)
    }

    func crop(width: CGFloat) -> UIImage? {
        guard let image = imageView.image, let geometry else { return nil }
        let part = geometry.keptPart(of: image.size, offset: contentOffset, zoom: zoomScale)
        guard part.width > 0, part.height > 0 else { return nil }
        let scale = width / part.width
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: (part.height * scale).rounded()), format: format).image { _ in
            image.draw(in: CGRect(x: -part.minX * scale, y: -part.minY * scale,
                                  width: image.size.width * scale, height: image.size.height * scale))
        }
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { onMove(true) }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { onMove(true) }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) { onMove(false) }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { if !willDecelerate { onMove(false) } }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { onMove(false) }
}
