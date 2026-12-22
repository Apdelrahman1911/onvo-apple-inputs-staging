import SwiftUI

/// On-brand vector illustrations for empty / error states — a SwiftUI port of the
/// web `empty-art.tsx` system: a 120×120 frame with a soft brand halo, line-art in
/// the theme-aware `.secondary` colour (the analog of the web's `currentColor`),
/// and a couple of brand-coloured sparkles. Pure `Path` drawing — no assets,
/// inverts cleanly in light/dark.
enum EmptyArt {
    case timeline, inbox, archive, sent, notifications, profile, bookmarks, search, discover, people, offline
}

struct EmptyArtView: View {
    let art: EmptyArt
    var size: CGFloat = 140

    var body: some View {
        ZStack {
            halo
            lineArt
            sparkleLayer
        }
        .frame(width: 120, height: 120)
        .scaleEffect(size / 120)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    // MARK: Layers

    private var halo: some View {
        ZStack {
            EA.circle(60, 58, 46).fill(OnvoColor.brand.opacity(0.07))
            EA.circle(60, 58, 30).fill(OnvoColor.brand.opacity(0.06))
        }
    }

    @ViewBuilder private var lineArt: some View {
        switch art {
        case .timeline:
            EA.fillStroke(EA.rrect(34, 40, 56, 22, 7), 0.05, 0)
            EA.fillStroke(EA.rrect(28, 52, 64, 34, 9), 0.06)
            EA.circle(42, 66, 6).fill(Color.secondary.opacity(0.25))
            EA.stroke(EA.line(54, 63, 80, 63), 0.7)
            EA.stroke(EA.line(54, 72, 70, 72), 0.4)
        case .inbox:
            EA.fillStroke(EA.rrect(47, 28, 26, 32, 6), 0.10)
            Text("?").font(.system(size: 17, weight: .bold)).foregroundStyle(OnvoColor.brand.opacity(0.9))
                .position(x: 60, y: 44)
            EA.fillStroke(EA.rrect(28, 52, 64, 38, 9), 0.06)
            EA.stroke(EA.poly([(30, 56), (60, 76), (90, 56)]))
        case .archive:
            EA.fillStroke(EA.rrect(28, 42, 64, 16, 5), 0.08)
            EA.fillStroke(EA.rrect(33, 58, 54, 30, 4), 0.05)
            EA.stroke(EA.line(52, 68, 68, 68), 0.7)
        case .sent:
            EA.fillStroke(EA.poly([(86, 40), (36, 60), (56, 66), (62, 84)], closed: true), 0.07)
            EA.stroke(EA.line(86, 40, 56, 66), 0.55)
            EA.stroke(EA.line(30, 74, 40, 74), 0.4)
            EA.stroke(EA.line(26, 82, 42, 82), 0.3)
        case .notifications:
            EA.fillStroke(EA.bell, 0.06)
            EA.stroke(EA.arc(60, 84, 6, 180, 360))   // clapper swing
        case .profile:
            EA.fillStroke(EA.circle(60, 50, 13), 0.08)
            EA.fillStroke(EA.dome(60, 86, 22), 0.06)
            EA.stroke(EA.dome(60, 86, 22))
        case .bookmarks:
            EA.fillStroke(EA.poly([(40, 34), (80, 34), (80, 86), (60, 73), (40, 86)], closed: true), 0.07)
        case .search:
            EA.fillStroke(EA.circle(54, 52, 18), 0.06)
            EA.stroke(EA.line(67, 65, 82, 80))
        case .discover:
            EA.fillStroke(EA.circle(60, 58, 26), 0.05)
            EA.poly([(60, 44), (67, 58), (60, 72), (53, 58)], closed: true).fill(OnvoColor.brand.opacity(0.18))
            EA.stroke(EA.poly([(60, 44), (67, 58), (60, 72), (53, 58)], closed: true))
            EA.circle(60, 58, 2.5).fill(Color.secondary.opacity(0.5))
        case .people:
            EA.fillStroke(EA.circle(78, 50, 9), 0.05, 0.55)
            EA.fillStroke(EA.dome(79, 80, 15), 0.04, 0.55)
            EA.fillStroke(EA.circle(48, 50, 11), 0.08, 0.9)
            EA.fillStroke(EA.dome(48, 84, 18), 0.06, 0.9)
        case .offline:
            EA.stroke(EA.arc(60, 80, 32, 222, 318))
            EA.stroke(EA.arc(60, 80, 22, 222, 318))
            EA.stroke(EA.arc(60, 80, 12, 222, 318))
            EA.circle(60, 80, 3).fill(Color.secondary.opacity(0.85))
            EA.line(40, 40, 84, 84).stroke(Color.secondary, style: .init(lineWidth: 4, lineCap: .round))
        }
    }

    @ViewBuilder private var sparkleLayer: some View {
        switch art {
        case .timeline: EA.sparkle(94, 42, 5, 0.9); EA.sparkle(28, 92, 3.5, 0.6)
        case .inbox: EA.sparkle(94, 46, 5, 0.9); EA.sparkle(28, 86, 3.5, 0.6)
        case .archive: EA.sparkle(90, 44, 4.5, 0.85); EA.sparkle(32, 88, 3, 0.5)
        case .sent: EA.sparkle(90, 62, 4.5, 0.85); EA.sparkle(40, 42, 3, 0.5)
        case .notifications: EA.sparkle(86, 44, 5, 0.9); EA.sparkle(34, 50, 3.5, 0.55)
        case .profile: EA.sparkle(88, 42, 4.5, 0.85); EA.sparkle(32, 56, 3, 0.5)
        case .bookmarks: EA.sparkle(88, 44, 4.5, 0.85); EA.sparkle(32, 80, 3, 0.5)
        case .search: EA.sparkle(86, 46, 4.5, 0.85); EA.sparkle(34, 82, 3, 0.5)
        case .discover: EA.sparkle(92, 40, 5, 0.9); EA.sparkle(30, 84, 3.5, 0.55)
        case .people: EA.sparkle(92, 74, 4, 0.8); EA.sparkle(30, 44, 3, 0.5)
        case .offline: EA.sparkle(90, 40, 4.5, 0.85)
        }
    }
}

/// Drawing helpers (file-scoped) — all coordinates in the 120×120 art space.
private enum EA {
    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }
    static func rrect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }
    static func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) -> Path {
        var p = Path(); p.move(to: CGPoint(x: x1, y: y1)); p.addLine(to: CGPoint(x: x2, y: y2)); return p
    }
    static func poly(_ pts: [(CGFloat, CGFloat)], closed: Bool = false) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: CGPoint(x: first.0, y: first.1))
        for pt in pts.dropFirst() { p.addLine(to: CGPoint(x: pt.0, y: pt.1)) }
        if closed { p.closeSubpath() }
        return p
    }
    /// Top-bulging semicircle (head→shoulders), filled-friendly.
    static func dome(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                 startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        p.closeSubpath()
        return p
    }
    static func arc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ start: Double, _ end: Double) -> Path {
        var p = Path()
        p.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                 startAngle: .degrees(start), endAngle: .degrees(end), clockwise: false)
        return p
    }
    /// A notification bell silhouette.
    static var bell: Path {
        var p = Path()
        p.move(to: CGPoint(x: 44, y: 78))
        p.addLine(to: CGPoint(x: 44, y: 58))
        p.addArc(center: CGPoint(x: 60, y: 58), radius: 16,
                 startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        p.addLine(to: CGPoint(x: 76, y: 78))
        p.closeSubpath()
        return p
    }
    /// 4-pointed star (web `Sparkle`), brand-coloured.
    static func sparkle(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ o: Double) -> some View {
        let k = s * 0.28
        var p = Path()
        p.move(to: CGPoint(x: x, y: y - s))
        p.addCurve(to: CGPoint(x: x + s, y: y), control1: CGPoint(x: x + k, y: y - k), control2: CGPoint(x: x + k, y: y - k))
        p.addCurve(to: CGPoint(x: x, y: y + s), control1: CGPoint(x: x + k, y: y + k), control2: CGPoint(x: x + k, y: y + k))
        p.addCurve(to: CGPoint(x: x - s, y: y), control1: CGPoint(x: x - k, y: y + k), control2: CGPoint(x: x - k, y: y + k))
        p.addCurve(to: CGPoint(x: x, y: y - s), control1: CGPoint(x: x - k, y: y - k), control2: CGPoint(x: x - k, y: y - k))
        return p.fill(OnvoColor.brand.opacity(o))
    }

    /// Stroke a path as 3pt round line-art in the muted colour.
    static func stroke(_ path: Path, _ opacity: Double = 0.85) -> some View {
        path.stroke(Color.secondary.opacity(opacity), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }
    /// Soft fill + round stroke (the web's `fillOpacity` rect/shape look).
    @ViewBuilder static func fillStroke(_ path: Path, _ fill: Double, _ stroke: Double = 0.85) -> some View {
        ZStack {
            if fill > 0 { path.fill(Color.secondary.opacity(fill)) }
            if stroke > 0 {
                path.stroke(Color.secondary.opacity(stroke), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
    }
}
