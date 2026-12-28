import SwiftUI

/// The pictures of empty and failed pages. Each one is drawn from the marks in
/// `EmptyArtMarks.swift`: ink lines on neutral shapes, with one part in solid lemon.
enum EmptyArt: String, CaseIterable, Identifiable {
    case timeline, inbox, archive, sent, notifications, profile, bookmarks, search, discover, people
    case games, rooms, reviews
    case offline, locked, wait, broken

    var id: Self { self }
}

struct EmptyArtView: View {
    let art: EmptyArt
    var size: CGFloat = 132

    var body: some View {
        Canvas { context, canvas in
            context.scaleBy(x: canvas.width / 120, y: canvas.height / 120)
            for mark in art.marks { mark.draw(in: context) }
        }
        .frame(width: size, height: size)
        // The paper plane flies in the reading direction.
        .flipsForRightToLeftLayoutDirection(art == .sent)
        .accessibilityHidden(true)
    }
}

/// How a mark is painted.
enum ArtPaint {
    /// A quiet shape in the back.
    case soft
    /// The main object: solid, with an ink outline, so it covers what is behind it.
    case body
    /// The one bright part.
    case lemon
    /// An outline, and the same on lemon.
    case line, lineOnLemon
    /// A thinner, quieter line for things like text.
    case detail
    /// A line in the page color that cuts a gap into what is below.
    case gap
}

private extension ArtMark {
    func draw(in context: GraphicsContext) {
        let path = shape.path
        switch paint {
        case .soft:
            context.fill(path, with: .color(OnvoColor.fillPressed))
        case .body:
            context.fill(path, with: .color(OnvoColor.cardRaised))
            context.stroke(path, with: .color(OnvoColor.text), style: Self.pen(3))
        case .lemon:
            context.fill(path, with: .color(OnvoColor.action))
            context.stroke(path, with: .color(OnvoColor.onAction), style: Self.pen(3))
        case .line:
            context.stroke(path, with: .color(OnvoColor.text), style: Self.pen(3))
        case .lineOnLemon:
            context.stroke(path, with: .color(OnvoColor.onAction), style: Self.pen(3))
        case .detail:
            context.stroke(path, with: .color(OnvoColor.textTertiary), style: Self.pen(3))
        case .gap:
            context.stroke(path, with: .color(OnvoColor.canvas), style: Self.pen(11))
        }
    }

    static func pen(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

private extension ArtShape {
    var path: Path {
        switch self {
        case .circle(let x, let y, let radius):
            return Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
        case .box(let x, let y, let width, let height, let radius):
            return Path(roundedRect: CGRect(x: x, y: y, width: width, height: height),
                        cornerRadius: radius, style: .continuous)
        case .path(let steps):
            return Path { path in
                for step in steps {
                    switch step {
                    case .move(let x, let y): path.move(to: CGPoint(x: x, y: y))
                    case .line(let x, let y): path.addLine(to: CGPoint(x: x, y: y))
                    case .curve(let x1, let y1, let x2, let y2, let x, let y):
                        path.addCurve(to: CGPoint(x: x, y: y), control1: CGPoint(x: x1, y: y1),
                                      control2: CGPoint(x: x2, y: y2))
                    case .close: path.closeSubpath()
                    }
                }
            }
        }
    }
}
