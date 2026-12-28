import SwiftUI
import UIKit

/// A drag that may close the viewer.
enum MediaDrag {
    case moved(CGSize)
    /// The finger left the screen at this downward speed, in points per second.
    case ended(speed: CGFloat)
}

/// A picture in a scroll view: pinch and double-tap to zoom, with the system's own feel for
/// bouncing, inertia and the edges.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    /// Reports downward drags of a picture that is not zoomed in.
    let allowsDrag: Bool
    let onTap: () -> Void
    let onDrag: (MediaDrag) -> Void

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView() }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        view.onTap = onTap
        view.onDrag = onDrag
        view.allowsDrag = allowsDrag
        view.show(image)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ZoomScrollView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: image.size)
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    var onTap: () -> Void = {}
    var onDrag: (MediaDrag) -> Void = { _ in }
    var allowsDrag = false

    private let imageView = UIImageView()
    private let dragDown = UIPanGestureRecognizer()
    /// The size and shape the picture was laid out for.
    private var fitted: (bounds: CGSize, ratio: CGFloat)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        backgroundColor = .clear
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        // At its normal size there is nothing to scroll, and the pager needs the touches.
        panGestureRecognizer.isEnabled = false
        imageView.accessibilityIgnoresInvertColors = true
        addSubview(imageView)
        addGestures()
    }

    required init?(coder: NSCoder) { nil }

    func show(_ image: UIImage) {
        guard imageView.image !== image else { return }
        // A still picture for readers who turned motion off.
        imageView.image = UIAccessibility.isReduceMotionEnabled ? image.images?.first ?? image : image
        setNeedsLayout()
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        fitIfNeeded()
        // Keeps a picture that is smaller than the screen in the middle.
        imageView.frame.origin = CGPoint(x: max(0, (bounds.width - imageView.frame.width) / 2),
                                         y: max(0, (bounds.height - imageView.frame.height) / 2))
    }

    /// Lays the picture out again for a new screen size or shape. The sharp version of the
    /// same picture replaces the blurry one without losing the zoom.
    private func fitIfNeeded() {
        guard let size = imageView.image?.size, size.width > 0, size.height > 0, bounds.width > 0, bounds.height > 0 else { return }
        let ratio = size.width / size.height
        if let fitted, fitted.bounds == bounds.size, abs(fitted.ratio - ratio) < 0.02 { return }
        fitted = (bounds.size, ratio)

        zoomScale = 1
        let scale = min(bounds.width / size.width, bounds.height / size.height)
        imageView.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
        contentSize = imageView.frame.size
        maximumZoomScale = max(4, fillScale * 1.5)
        panGestureRecognizer.isEnabled = false
    }

    /// The zoom at which the picture covers the whole screen.
    private var fillScale: CGFloat {
        let size = imageView.bounds.size
        guard size.width > 0, size.height > 0 else { return 1 }
        return max(bounds.width / size.width, bounds.height / size.height)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { setNeedsLayout() }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        panGestureRecognizer.isEnabled = scale > 1.01
    }

    // MARK: Gestures

    private func addGestures() {
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom))
        doubleTap.numberOfTapsRequired = 2
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.require(toFail: doubleTap)
        dragDown.addTarget(self, action: #selector(dragged))
        dragDown.maximumNumberOfTouches = 1
        for gesture in [doubleTap, tap, dragDown] { addGestureRecognizer(gesture) }
    }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        guard gesture === dragDown else { return super.gestureRecognizerShouldBegin(gesture) }
        let speed = dragDown.velocity(in: self)
        // Sideways belongs to the pager.
        return allowsDrag && zoomScale <= 1.01 && speed.y > abs(speed.x)
    }

    @objc private func tapped() { onTap() }

    @objc private func dragged() {
        // Measured in the window, because the view itself moves along with the finger.
        let translation = dragDown.translation(in: window)
        switch dragDown.state {
        case .changed:
            onDrag(.moved(CGSize(width: translation.x, height: translation.y)))
        case .ended:
            onDrag(.ended(speed: dragDown.velocity(in: window).y))
        case .cancelled, .failed:
            onDrag(.moved(.zero))
        default:
            break
        }
    }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        guard zoomScale <= 1.01 else { return setZoomScale(1, animated: true) }
        let scale = min(max(2.5, fillScale), maximumZoomScale)
        let point = gesture.location(in: imageView)
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
             animated: true)
    }
}
