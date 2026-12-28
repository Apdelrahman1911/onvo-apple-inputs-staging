import Foundation

/// One step of a picture, in a square of 120 by 120. Pure data, so the drawings can also
/// be looked at outside of an app.
struct ArtMark {
    let shape: ArtShape
    let paint: ArtPaint

    init(_ shape: ArtShape, _ paint: ArtPaint) {
        self.shape = shape
        self.paint = paint
    }
}

enum ArtShape {
    enum Step {
        case move(Double, Double)
        case line(Double, Double)
        case curve(Double, Double, Double, Double, Double, Double)
        case close
    }

    /// Center and radius.
    case circle(Double, Double, Double)
    /// Origin, size and corner radius.
    case box(Double, Double, Double, Double, Double)
    case path([Step])

    static func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> ArtShape {
        .path([.move(x1, y1), .line(x2, y2)])
    }

    /// Five points, the first one up.
    static func star(_ x: Double, _ y: Double, _ radius: Double) -> ArtShape {
        let steps = (0..<10).map { index -> Step in
            let angle = Double(index) * .pi / 5 - .pi / 2
            let reach = index.isMultiple(of: 2) ? radius : radius * 0.52
            let (px, py) = (x + cos(angle) * reach, y + sin(angle) * reach)
            return index == 0 ? .move(px, py) : .line(px, py)
        }
        return .path(steps + [.close])
    }
}

extension EmptyArt {
    var marks: [ArtMark] {
        switch self {
        case .timeline: [
            ArtMark(.box(38, 22, 58, 40, 12), .soft),
            ArtMark(.box(22, 38, 72, 52, 14), .body),
            ArtMark(.circle(40, 56, 8), .lemon),
            ArtMark(.line(56, 53, 80, 53), .line),
            ArtMark(.line(56, 62, 70, 62), .detail),
            ArtMark(.line(34, 77, 72, 77), .detail),
        ]
        case .inbox: [
            ArtMark(.path([.move(22, 44), .curve(22, 33, 29, 26, 40, 26), .line(70, 26), .curve(81, 26, 88, 33, 88, 44),
                           .line(88, 52), .curve(88, 63, 81, 70, 70, 70), .line(44, 70), .line(30, 80), .line(30, 68),
                           .curve(25, 65, 22, 59, 22, 52), .close]), .body),
            ArtMark(.line(38, 42, 70, 42), .line),
            ArtMark(.line(38, 53, 54, 53), .detail),
            ArtMark(.box(60, 60, 40, 30, 14), .lemon),
            ArtMark(.line(71, 75, 71.1, 75), .lineOnLemon),
            ArtMark(.line(80, 75, 80.1, 75), .lineOnLemon),
            ArtMark(.line(89, 75, 89.1, 75), .lineOnLemon),
        ]
        case .archive: [
            ArtMark(.box(38, 20, 44, 30, 8), .soft),
            ArtMark(.box(30, 48, 60, 44, 10), .body),
            ArtMark(.box(24, 34, 72, 20, 8), .body),
            ArtMark(.box(48, 64, 24, 10, 5), .lemon),
        ]
        case .sent: [
            ArtMark(.line(22, 82, 36, 82), .detail),
            ArtMark(.line(30, 93, 48, 93), .detail),
            ArtMark(.path([.move(96, 26), .line(24, 52), .line(50, 64), .line(64, 92), .close]), .body),
            ArtMark(.path([.move(96, 26), .line(50, 64), .line(64, 92), .close]), .lemon),
            ArtMark(.path([.move(96, 26), .line(24, 52), .line(50, 64), .line(64, 92), .close]), .line),
        ]
        case .notifications: [
            ArtMark(.path([.move(49, 82), .curve(50, 97, 70, 97, 71, 82)]), .line),
            ArtMark(.path([.move(30, 80), .curve(40, 71, 38, 62, 38, 52), .curve(38, 37, 47, 28, 60, 28),
                           .curve(73, 28, 82, 37, 82, 52), .curve(82, 62, 80, 71, 90, 80), .close]), .body),
            ArtMark(.circle(82, 36, 13), .lemon),
        ]
        case .profile: [
            ArtMark(.box(26, 24, 68, 72, 18), .body),
            ArtMark(.circle(60, 50, 11), .lemon),
            ArtMark(.path([.move(40, 80), .curve(43, 65, 77, 65, 80, 80)]), .line),
        ]
        case .bookmarks: [
            ArtMark(.box(48, 20, 44, 58, 10), .soft),
            ArtMark(.path([.move(34, 42), .curve(34, 34, 39, 29, 47, 29), .line(67, 29), .curve(75, 29, 80, 34, 80, 42),
                           .line(80, 94), .line(57, 78), .line(34, 94), .close]), .body),
            ArtMark(.star(57, 53, 12), .lemon),
        ]
        case .search: [
            ArtMark(.circle(78, 36, 14), .soft),
            ArtMark(.line(73, 73, 94, 94), .line),
            ArtMark(.circle(54, 54, 28), .body),
            ArtMark(.circle(54, 54, 13), .lemon),
        ]
        case .discover: [
            ArtMark(.circle(60, 60, 37), .body),
            ArtMark(.path([.move(80, 40), .line(68, 68), .line(40, 80), .line(52, 52), .close]), .lemon),
            ArtMark(.line(60, 60, 60.1, 60), .lineOnLemon),
        ]
        case .people: [
            ArtMark(.circle(80, 46, 11), .lemon),
            ArtMark(.path([.move(62, 90), .curve(62, 60, 100, 60, 100, 90), .close]), .lemon),
            ArtMark(.circle(46, 42, 14), .body),
            ArtMark(.path([.move(20, 92), .curve(20, 56, 72, 56, 72, 92), .close]), .body),
        ]
        case .games: [
            ArtMark(.path([.move(40, 38), .line(80, 38), .curve(96, 38, 104, 58, 104, 76), .curve(104, 92, 90, 94, 83, 83),
                           .line(77, 74), .line(43, 74), .line(37, 83), .curve(30, 94, 16, 92, 16, 76),
                           .curve(16, 58, 24, 38, 40, 38), .close]), .body),
            ArtMark(.line(42, 48, 42, 64), .line),
            ArtMark(.line(34, 56, 50, 56), .line),
            ArtMark(.circle(73, 50, 5.5), .lemon),
            ArtMark(.circle(87, 60, 5.5), .lemon),
        ]
        case .rooms: [
            // Four seats tucked under a round table, one of them taken.
            ArtMark(.circle(34, 34, 14), .lemon),
            ArtMark(.circle(86, 34, 14), .body),
            ArtMark(.circle(34, 86, 14), .body),
            ArtMark(.circle(86, 86, 14), .body),
            ArtMark(.circle(60, 60, 29), .body),
            ArtMark(.line(48, 60, 72, 60), .line),
            ArtMark(.line(60, 48, 60, 72), .line),
        ]
        case .reviews: [
            ArtMark(.path([.move(20, 44), .curve(20, 32, 28, 24, 40, 24), .line(80, 24), .curve(92, 24, 100, 32, 100, 44),
                           .line(100, 60), .curve(100, 72, 92, 80, 80, 80), .line(56, 80), .line(38, 96), .line(38, 80),
                           .curve(27, 79, 20, 71, 20, 60), .close]), .body),
            ArtMark(.star(60, 53, 17), .lemon),
        ]
        case .offline: [
            ArtMark(.path([.move(22, 52), .curve(43, 31, 77, 31, 98, 52)]), .detail),
            ArtMark(.path([.move(35, 66), .curve(49, 52, 71, 52, 85, 66)]), .line),
            ArtMark(.circle(60, 84, 8), .lemon),
            ArtMark(.line(32, 28, 88, 84), .gap),
            ArtMark(.line(32, 28, 88, 84), .line),
        ]
        case .locked: [
            ArtMark(.path([.move(43, 56), .line(43, 43), .curve(43, 20, 77, 20, 77, 43), .line(77, 56)]), .line),
            ArtMark(.box(30, 52, 60, 44, 13), .body),
            ArtMark(.circle(60, 70, 7), .lemon),
            ArtMark(.line(60, 79, 60, 84), .line),
        ]
        case .wait: [
            ArtMark(.circle(60, 60, 37), .body),
            ArtMark(.path([.move(60, 60), .line(60, 34), .curve(75, 34, 86, 45, 86, 60), .close]), .lemon),
        ]
        case .broken: [
            ArtMark(.line(48, 96, 72, 96), .line),
            ArtMark(.box(20, 34, 72, 50, 13), .body),
            ArtMark(.line(43, 52, 43, 56), .line),
            ArtMark(.line(65, 52, 65, 56), .line),
            ArtMark(.path([.move(45, 71), .curve(49, 65, 59, 65, 63, 71)]), .line),
            ArtMark(.path([.move(92, 14), .line(74, 40), .line(87, 40), .line(82, 60), .line(102, 31), .line(89, 31), .close]),
                    .lemon),
        ]
        }
    }
}
