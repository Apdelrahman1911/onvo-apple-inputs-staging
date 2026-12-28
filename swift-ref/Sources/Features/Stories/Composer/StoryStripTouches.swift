import SwiftUI
import UIKit

/// The fingers on the row of photos: a tap, or a hold that lifts one and carries it along. The
/// recognizers of the system settle who gets a finger, so the row still scrolls and the sheet still
/// moves. While something is carried to an edge, the row scrolls by itself.
struct StoryStripTouches: UIViewRepresentable {
    /// The numbers are measured from the left edge of the row.
    enum Touch { case tapped(CGFloat), lifted(CGFloat), moved(CGFloat), dropped }

    let perform: (Touch) -> Void

    func makeUIView(context: Context) -> StripTouchView { StripTouchView() }
    func updateUIView(_ view: StripTouchView, context: Context) { view.perform = perform }
    static func dismantleUIView(_ view: StripTouchView, coordinator: ()) { view.stop() }
}

final class StripTouchView: UIView {
    var perform: (StoryStripTouches.Touch) -> Void = { _ in }
    private lazy var hold = UILongPressGestureRecognizer(target: self, action: #selector(held))
    private var edgeTimer: CADisplayLink?

    /// This close to an edge the row begins to scroll.
    private static let edge: CGFloat = 52
    private static let fastest: CGFloat = 9

    override init(frame: CGRect) {
        super.init(frame: frame)
        hold.minimumPressDuration = 0.22
        addGestureRecognizer(hold)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    required init?(coder: NSCoder) { nil }

    @objc private func tapped(_ tap: UITapGestureRecognizer) { perform(.tapped(tap.location(in: self).x)) }

    @objc private func held(_ hold: UILongPressGestureRecognizer) {
        switch hold.state {
        case .began:
            perform(.lifted(hold.location(in: self).x))
            let timer = CADisplayLink(target: self, selector: #selector(scrollAtEdge))
            timer.add(to: .main, forMode: .common)
            edgeTimer = timer
        case .changed:
            perform(.moved(hold.location(in: self).x))
        case .ended, .cancelled, .failed:
            stop()
            perform(.dropped)
        default: break
        }
    }

    /// The timer holds on to this view until it is stopped.
    func stop() {
        edgeTimer?.invalidate()
        edgeTimer = nil
    }

    @objc private func scrollAtEdge() {
        var parent = superview
        while let view = parent, !(view is UIScrollView) { parent = view.superview }
        guard let row = parent as? UIScrollView else { return }
        let x = hold.location(in: row).x - row.bounds.minX
        let pull = x < Self.edge ? x - Self.edge : max(0, x - (row.bounds.width - Self.edge))
        guard pull != 0 else { return }
        let step = min(max(pull / Self.edge, -1), 1) * Self.fastest
        let inset = row.adjustedContentInset
        let end = max(-inset.left, row.contentSize.width + inset.right - row.bounds.width)
        let next = min(max(row.contentOffset.x + step, -inset.left), end)
        guard next != row.contentOffset.x else { return }
        row.contentOffset.x = next
        // The finger stands still, but the row under it has moved.
        perform(.moved(hold.location(in: self).x))
    }
}
