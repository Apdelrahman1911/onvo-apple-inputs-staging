import Foundation

/// The numbers behind the crop screen.
struct CropGeometry: Equatable {
    let screen: CGSize
    /// The part of the screen that is kept.
    let frame: CGRect

    /// The largest frame of this shape inside the area left by the bars.
    /// - Parameter aspect: width divided by height.
    init(screen: CGSize, aspect: CGFloat, top: CGFloat, bottom: CGFloat, side: CGFloat = 16) {
        self.screen = screen
        let room = CGSize(width: max(1, screen.width - 2 * side), height: max(1, screen.height - top - bottom))
        let width = min(room.width, room.height * aspect)
        let size = CGSize(width: width, height: width / aspect)
        frame = CGRect(x: (screen.width - size.width) / 2, y: top + (room.height - size.height) / 2,
                       width: size.width, height: size.height)
    }

    /// How far each side of the picture can go from the edge of the screen: up to the frame.
    var margins: (top: CGFloat, side: CGFloat, bottom: CGFloat) {
        (frame.minY, frame.minX, max(0, screen.height - frame.maxY))
    }

    /// Where the top left corner of the screen is on a zoomed picture of this size when the
    /// middle of the picture is in the middle of the frame.
    func centeredOffset(for zoomed: CGSize) -> CGPoint {
        CGPoint(x: zoomed.width / 2 - frame.midX, y: zoomed.height / 2 - frame.midY)
    }

    /// The smallest zoom at which a picture still covers the frame.
    func coveringZoom(for picture: CGSize) -> CGFloat {
        guard picture.width > 0, picture.height > 0 else { return 1 }
        return max(frame.width / picture.width, frame.height / picture.height)
    }

    /// The part of the picture that is inside the frame, in points of the picture.
    /// - Parameter offset: where the top left corner of the screen is on the zoomed picture.
    func keptPart(of picture: CGSize, offset: CGPoint, zoom: CGFloat) -> CGRect {
        let size = CGSize(width: min(frame.width / zoom, picture.width), height: min(frame.height / zoom, picture.height))
        // While it bounces, the picture can be a little outside the frame.
        let x = min(max((offset.x + frame.minX) / zoom, 0), picture.width - size.width)
        let y = min(max((offset.y + frame.minY) / zoom, 0), picture.height - size.height)
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    /// Where a scroll view has to stand to show this part of the picture in the frame.
    /// - Parameter part: in shares of the picture, from 0 to 1.
    func placement(of part: CGRect, in picture: CGSize) -> (offset: CGPoint, zoom: CGFloat) {
        let smallest = coveringZoom(for: picture)
        let zoom = max(smallest, frame.width / max(1, part.width * picture.width))
        return (CGPoint(x: part.minX * picture.width * zoom - frame.minX, y: part.minY * picture.height * zoom - frame.minY), zoom)
    }
}
