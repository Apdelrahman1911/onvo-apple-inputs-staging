#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Where the thumbnails of a new story stand. Measured from the left edge in every language, like
/// the finger that moves them.
struct StoryStrip: Equatable, Sendable {
    static let thumb = CGSize(width: 54, height: 96)
    static let spacing: CGFloat = 8
    private static let step = thumb.width + spacing

    let count: Int
    /// The first photo stands on the right.
    let isRightToLeft: Bool

    var width: CGFloat { count == 0 ? 0 : CGFloat(count) * Self.step - Self.spacing }

    /// The left edge of a thumbnail.
    func left(of place: Int) -> CGFloat { CGFloat(isRightToLeft ? count - 1 - place : place) * Self.step }

    /// The place that is nearest to this point.
    func place(at x: CGFloat) -> Int {
        let column = min(max(Int(((x - Self.thumb.width / 2) / Self.step).rounded()), 0), max(0, count - 1))
        return isRightToLeft ? count - 1 - column : column
    }

    /// Nobody can pull a thumbnail out of its row.
    func held(at left: CGFloat) -> CGFloat { min(max(left, -Self.spacing), width - Self.thumb.width + Self.spacing) }
}
