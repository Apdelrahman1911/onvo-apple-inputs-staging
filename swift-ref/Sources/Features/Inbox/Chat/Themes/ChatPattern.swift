import SwiftUI

/// The line drawing behind a chat. Every theme has its own. It is drawn and not a picture, so it is sharp at every size.
enum ChatPattern: Equatable {
    case signs, waves, sparks, petals, leaves, ridges, stars, facets, cherries, pixels, flow
}

struct ChatPatternView: View {
    let pattern: ChatPattern
    let ink: [Color]
    let ground: Color
    var zoom: CGFloat = 1

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: zoom, y: zoom)
            let pen = Pen(area: CGSize(width: size.width / zoom, height: size.height / zoom), ink: ink, ground: ground)
            pen.draw(pattern, context)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct Pen {
    let area: CGSize
    let ink: [Color]
    let ground: Color

    private var line: GraphicsContext.Shading { .color(ink.first ?? .clear) }

    func draw(_ pattern: ChatPattern, _ context: GraphicsContext) {
        switch pattern {
        case .signs: signs(context)
        case .waves: waves(context)
        case .sparks: sparks(context)
        case .petals: petals(context)
        case .leaves: leaves(context)
        case .ridges: ridges(context)
        case .stars: stars(context)
        case .facets: facets(context)
        case .cherries: cherries(context)
        case .pixels: pixels(context)
        case .flow: flow(context)
        }
    }

    /// Places in rows, every other row moved by half a step.
    private func rows(_ x: CGFloat, _ y: CGFloat, _ body: (CGPoint, Int) -> Void) {
        for row in 0 ... Int(area.height / y) + 1 {
            for column in 0 ... Int(area.width / x) + 1 {
                body(CGPoint(x: CGFloat(column) * x + (row % 2 == 0 ? 0 : x / 2), y: CGFloat(row) * y), row * 7 + column * 3)
            }
        }
    }

    private func at(_ point: CGPoint, turned degrees: Double, _ context: GraphicsContext) -> GraphicsContext {
        var context = context
        context.translateBy(x: point.x, y: point.y)
        context.rotate(by: .degrees(degrees))
        return context
    }

    // MARK: Lemon

    private func signs(_ context: GraphicsContext) {
        let sign = OnvoSign().path(in: CGRect(x: -44, y: -23, width: 88, height: 46))
        rows(150, 96) { point, _ in at(point, turned: -16, context).stroke(sign, with: line, lineWidth: 1) }
    }

    // MARK: Tide

    /// Scales of round waves. Each row covers the lower half of the one above it.
    private func waves(_ context: GraphicsContext) {
        let radius: CGFloat = 42
        for row in 0 ... Int(area.height / (radius / 2)) + 3 {
            for column in -1 ... Int(area.width / (radius * 2)) + 1 {
                let center = CGPoint(x: CGFloat(column) * radius * 2 + (row % 2 == 0 ? 0 : radius), y: CGFloat(row) * radius / 2)
                context.fill(circle(center, radius), with: .color(ground))
                for part in [1, 0.74, 0.48, 0.22] { context.stroke(circle(center, radius * part), with: line, lineWidth: 1) }
            }
        }
    }

    private func circle(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    // MARK: Ember

    /// They rise from the bottom and get fewer on the way.
    private func sparks(_ context: GraphicsContext) {
        var random = Dice(seed: 11)
        for _ in 0 ..< Int(area.width * area.height / 1500) {
            let height = random.next()
            let point = CGPoint(x: random.next() * area.width, y: area.height * height.squareRoot())
            let size = 1 + 3.4 * random.next() * random.next() * (0.4 + height)
            var context = at(point, turned: 45, context)
            context.opacity = 0.25 + 0.75 * height
            context.fill(Path(roundedRect: CGRect(x: -size, y: -size, width: size * 2, height: size * 2), cornerRadius: size * 0.35), with: line)
        }
    }

    // MARK: Orchid

    /// Circles through the centers of their neighbours, which gives flowers of six petals.
    private func petals(_ context: GraphicsContext) {
        let radius: CGFloat = 46
        rows(radius, radius * 0.866) { point, _ in context.stroke(circle(point, radius), with: line, lineWidth: 0.9) }
    }

    // MARK: Moss

    private func leaves(_ context: GraphicsContext) {
        var leaf = Path()
        leaf.move(to: CGPoint(x: 0, y: -26))
        leaf.addCurve(to: CGPoint(x: 0, y: 22), control1: CGPoint(x: 21, y: -10), control2: CGPoint(x: 15, y: 16))
        leaf.addCurve(to: CGPoint(x: 0, y: -26), control1: CGPoint(x: -15, y: 16), control2: CGPoint(x: -21, y: -10))
        leaf.move(to: CGPoint(x: 0, y: -15))
        leaf.addLine(to: CGPoint(x: 0, y: 33))
        for (y, reach) in [(-5.0, 8.0), (5, 9.5), (14, 7.5)] {
            leaf.move(to: CGPoint(x: -reach, y: y - 6))
            leaf.addQuadCurve(to: CGPoint(x: 0, y: y + 2), control: CGPoint(x: -reach * 0.4, y: y - 1))
            leaf.addQuadCurve(to: CGPoint(x: reach, y: y - 6), control: CGPoint(x: reach * 0.4, y: y - 1))
        }
        let turns: [Double] = [-34, 58, 142, -96, 14, 201, 96, -150]
        rows(92, 70) { point, index in
            at(point, turned: turns[index % turns.count], context).stroke(leaf, with: line, style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }

    // MARK: Dune

    /// Ridges one behind the other. Each hides what is behind it.
    private func ridges(_ context: GraphicsContext) {
        for row in 0 ... Int(area.height / 21) + 2 {
            let place = Double(row), base = place * 21 - 14
            func height(_ x: CGFloat) -> CGFloat {
                let slow = sin(Double(x) / 84 + place * 0.62) * 15, quick = sin(Double(x) / 37 - place * 0.41) * 5
                return base + slow + quick
            }
            var ridge = Path()
            ridge.move(to: CGPoint(x: -4, y: height(-4)))
            for x in stride(from: CGFloat(0), through: area.width + 6, by: 6) { ridge.addLine(to: CGPoint(x: x, y: height(x))) }
            var hill = ridge
            hill.addLine(to: CGPoint(x: area.width + 6, y: base + 60))
            hill.addLine(to: CGPoint(x: -4, y: base + 60))
            context.fill(hill, with: .color(ground))
            context.stroke(ridge, with: line, lineWidth: 1)
        }
    }

    // MARK: Midnight

    private func stars(_ context: GraphicsContext) {
        var random = Dice(seed: 5)
        for _ in 0 ..< Int(area.width * area.height / 2600) {
            var context = context
            context.opacity = 0.35 + 0.65 * random.next()
            context.fill(circle(CGPoint(x: random.next() * area.width, y: random.next() * area.height), 0.6 + random.next() * 0.9), with: line)
        }
        // Constellations, each in a field of its own.
        let shapes: [[CGPoint]] = [
            [CGPoint(x: 10, y: 60), CGPoint(x: 38, y: 34), CGPoint(x: 70, y: 40), CGPoint(x: 98, y: 14), CGPoint(x: 128, y: 30)],
            [CGPoint(x: 18, y: 12), CGPoint(x: 30, y: 48), CGPoint(x: 66, y: 62), CGPoint(x: 92, y: 38), CGPoint(x: 66, y: 62), CGPoint(x: 78, y: 92)],
            [CGPoint(x: 14, y: 40), CGPoint(x: 48, y: 20), CGPoint(x: 78, y: 44), CGPoint(x: 52, y: 70), CGPoint(x: 14, y: 40)],
        ]
        rows(210, 168) { point, index in
            let context = at(CGPoint(x: point.x - 40, y: point.y + 26), turned: Double(index % 5) * 9 - 18, context)
            let shape = shapes[index % shapes.count]
            var path = Path()
            path.addLines(shape)
            var faint = context
            faint.opacity = 0.5
            faint.stroke(path, with: line, lineWidth: 0.8)
            for star in shape { context.fill(sparkle(star, 5.5), with: line) }
        }
    }

    /// A star with four fine points.
    private func sparkle(_ center: CGPoint, _ size: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - size))
        for (x, y) in [(1.0, 0.0), (0, 1), (-1, 0), (0, -1)] {
            path.addQuadCurve(to: CGPoint(x: center.x + x * size, y: center.y + y * size), control: center)
        }
        return path
    }

    // MARK: Frost

    /// Triangles with a line from every corner to the middle, which gives crystals of six arms.
    private func facets(_ context: GraphicsContext) {
        let side: CGFloat = 76, height = side * 0.866
        var path = Path()
        func triangle(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) {
            let middle = CGPoint(x: (a.x + b.x + c.x) / 3, y: (a.y + b.y + c.y) / 3)
            for corner in [a, b, c] {
                path.move(to: corner)
                path.addLine(to: middle)
            }
            path.move(to: a)
            path.addLine(to: b)
            path.addLine(to: c)
            path.closeSubpath()
        }
        for row in 0 ... Int(area.height / height) + 1 {
            for column in -1 ... Int(area.width / side) + 1 {
                let x = CGFloat(column) * side + (row % 2 == 0 ? 0 : side / 2), y = CGFloat(row) * height
                triangle(CGPoint(x: x, y: y), CGPoint(x: x + side, y: y), CGPoint(x: x + side / 2, y: y + height))
                triangle(CGPoint(x: x + side, y: y), CGPoint(x: x + side * 1.5, y: y + height), CGPoint(x: x + side / 2, y: y + height))
            }
        }
        context.stroke(path, with: line, lineWidth: 0.7)
    }

    // MARK: Cherry

    private func cherries(_ context: GraphicsContext) {
        var pair = Path()
        pair.addEllipse(in: CGRect(x: -20, y: 5, width: 17, height: 17))
        pair.addEllipse(in: CGRect(x: 3, y: 9, width: 17, height: 17))
        pair.move(to: CGPoint(x: -11, y: 6))
        pair.addQuadCurve(to: CGPoint(x: 7, y: -20), control: CGPoint(x: -9, y: -10))
        pair.addQuadCurve(to: CGPoint(x: 11, y: 10), control: CGPoint(x: 13, y: -6))
        // The leaf.
        pair.move(to: CGPoint(x: 7, y: -20))
        pair.addQuadCurve(to: CGPoint(x: 27, y: -17), control: CGPoint(x: 17, y: -29))
        pair.addQuadCurve(to: CGPoint(x: 7, y: -20), control: CGPoint(x: 16, y: -10))
        // The light on the fruit.
        pair.move(to: CGPoint(x: -16, y: 14))
        pair.addQuadCurve(to: CGPoint(x: -12, y: 9), control: CGPoint(x: -16, y: 10))
        pair.move(to: CGPoint(x: 7, y: 18))
        pair.addQuadCurve(to: CGPoint(x: 11, y: 13), control: CGPoint(x: 7, y: 14))
        let turns: [Double] = [-12, 18, -26, 8, 24, -6]
        rows(98, 66) { point, index in
            at(point, turned: turns[index % turns.count], context).stroke(pair, with: line, style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
    }

    // MARK: Arcade

    /// Things to find in a game, eight by eight.
    private static let sprites: [[String]] = [
        [".##..##.", "########", "########", "########", ".######.", "..####..", "...##...", "........"],
        ["......##", ".....###", "....###.", "#..###..", "##.##...", ".###....", "..##....", "##..#..."],
        ["...##...", "...##...", "..####..", ".#....#.", "#......#", "########", "########", ".######."],
        ["........", ".###....", "#...#...", "#...####", "#...#.##", ".###..#.", "........", "........"],
        ["........", ".######.", "##.##.##", "########", ".######.", "..####..", "...##...", "........"],
        ["........", "#..##..#", "#.####.#", "########", "########", "########", "........", "########"],
        ["....##..", "...##...", "..##....", ".######.", "....##..", "...##...", "..##....", ".#......"],
        ["........", ".######.", "##.##.##", "#.####.#", "########", ".##..##.", "........", "........"],
    ]

    private func pixels(_ context: GraphicsContext) {
        let size: CGFloat = 3.1
        rows(84, 58) { point, index in
            var path = Path()
            for (y, row) in Self.sprites[index % Self.sprites.count].enumerated() {
                for (x, mark) in row.enumerated() where mark == "#" {
                    path.addRect(CGRect(x: point.x + (CGFloat(x) - 4) * size, y: point.y + (CGFloat(y) - 4) * size, width: size, height: size))
                }
            }
            context.fill(path, with: line)
        }
    }

    // MARK: Aurora

    /// Threads that move together, from one color into the next.
    private func flow(_ context: GraphicsContext) {
        var threads = Path()
        for start in stride(from: CGFloat(-60), through: area.width + 60, by: 11) {
            for (index, y) in stride(from: CGFloat(-8), through: area.height + 14, by: 14).enumerated() {
                let wide = sin(Double(y) / 150 + Double(start) / 130) * 44, fine = sin(Double(y) / 61 - Double(start) / 74) * 13
                let point = CGPoint(x: start + wide + fine, y: y)
                if index == 0 { threads.move(to: point) } else { threads.addLine(to: point) }
            }
        }
        context.stroke(threads, with: .linearGradient(Gradient(colors: ink), startPoint: .zero, endPoint: CGPoint(x: area.width, y: area.height)), lineWidth: 1)
    }
}

/// The same numbers every time, so a drawing never changes.
private struct Dice {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 }

    /// From 0 to 1.
    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((value ^ (value >> 31)) >> 11) / Double(1 << 53)
    }
}
