import Foundation

/// The drawing commands of an SVG `d` attribute, so brand artwork keeps the exact paths of
/// the web client. Covers what that artwork uses: every command except the short curves
/// `S` and `T`.
struct SVGPath: Equatable, Sendable {
    enum Step: Equatable, Sendable {
        case move(CGPoint)
        case line(CGPoint)
        case quad(CGPoint, control: CGPoint)
        case cubic(CGPoint, control1: CGPoint, control2: CGPoint)
        case close
    }

    let steps: [Step]

    /// Nil when the text holds something this reader does not know.
    init?(_ text: String) {
        var reader = Reader(text)
        guard let steps = reader.steps() else { return nil }
        self.steps = steps
    }
}

private struct Reader {
    private let text: [UInt8]
    private var index = 0
    private var point = CGPoint.zero
    private var start = CGPoint.zero
    private var result: [SVGPath.Step] = []

    init(_ text: String) { self.text = Array(text.utf8) }

    mutating func steps() -> [SVGPath.Step]? {
        var command: UInt8?
        while skipSeparators() {
            if isLetter(text[index]) {
                command = text[index]
                index += 1
            } else if command == UInt8(ascii: "M") {
                // More numbers after a move are lines.
                command = UInt8(ascii: "L")
            } else if command == UInt8(ascii: "m") {
                command = UInt8(ascii: "l")
            } else if command == nil || isClose(command) {
                return nil
            }
            guard let command, draw(command) else { return nil }
        }
        return result
    }

    private mutating func draw(_ command: UInt8) -> Bool {
        let isRelative = command >= UInt8(ascii: "a")
        let origin = isRelative ? point : .zero
        switch Character(UnicodeScalar(command)).uppercased() {
        case "M":
            guard let end = pair(from: origin) else { return false }
            start = end
            add(.move(end), to: end)
        case "L":
            guard let end = pair(from: origin) else { return false }
            add(.line(end), to: end)
        case "H":
            guard let x = number() else { return false }
            let end = CGPoint(x: origin.x + x, y: point.y)
            add(.line(end), to: end)
        case "V":
            guard let y = number() else { return false }
            let end = CGPoint(x: point.x, y: origin.y + y)
            add(.line(end), to: end)
        case "Q":
            guard let control = pair(from: origin), let end = pair(from: origin) else { return false }
            add(.quad(end, control: control), to: end)
        case "C":
            guard let first = pair(from: origin), let second = pair(from: origin), let end = pair(from: origin) else { return false }
            add(.cubic(end, control1: first, control2: second), to: end)
        case "A":
            guard let rx = number(), let ry = number(), let turn = number(), let large = flag(), let sweep = flag(),
                  let end = pair(from: origin) else { return false }
            addArc(to: end, rx: abs(rx), ry: abs(ry), turn: turn * .pi / 180, isLarge: large, isSweep: sweep)
            point = end
        case "Z":
            add(.close, to: start)
        default:
            return false
        }
        return true
    }

    private mutating func add(_ step: SVGPath.Step, to end: CGPoint) {
        result.append(step)
        point = end
    }

    // MARK: Arcs

    /// Turns an elliptical arc into curves of at most a quarter turn each, as described in
    /// the SVG specification, "Conversion from endpoint to center parameterization".
    private mutating func addArc(to end: CGPoint, rx: CGFloat, ry: CGFloat, turn: CGFloat, isLarge: Bool, isSweep: Bool) {
        guard end != point else { return }
        guard rx > 0, ry > 0 else { return result.append(.line(end)) }
        let cosTurn = cos(turn), sinTurn = sin(turn)
        let half = CGPoint(x: (point.x - end.x) / 2, y: (point.y - end.y) / 2)
        let x = cosTurn * half.x + sinTurn * half.y
        let y = cosTurn * half.y - sinTurn * half.x

        // Radii that are too small to reach the end grow until they do.
        let grow = max(1, ((x * x) / (rx * rx) + (y * y) / (ry * ry)).squareRoot())
        let rx = rx * grow, ry = ry * grow
        let reach = rx * rx * y * y + ry * ry * x * x
        let factor = (max(0, rx * rx * ry * ry - reach) / reach).squareRoot() * (isLarge == isSweep ? -1 : 1)
        let cx = factor * rx * y / ry, cy = -factor * ry * x / rx
        let center = CGPoint(x: cosTurn * cx - sinTurn * cy + (point.x + end.x) / 2,
                             y: sinTurn * cx + cosTurn * cy + (point.y + end.y) / 2)

        let from = atan2((y - cy) / ry, (x - cx) / rx)
        var sweep = atan2((-y - cy) / ry, (-x - cx) / rx) - from
        if isSweep, sweep < 0 { sweep += 2 * .pi }
        if !isSweep, sweep > 0 { sweep -= 2 * .pi }

        func place(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: center.x + cosTurn * rx * x - sinTurn * ry * y,
                    y: center.y + sinTurn * rx * x + cosTurn * ry * y)
        }
        let count = max(1, Int((abs(sweep) / (.pi / 2) - 0.001).rounded(.up)))
        let step = sweep / CGFloat(count)
        let pull = 4 / 3 * tan(step / 4)
        for piece in 0..<count {
            let a = from + CGFloat(piece) * step, b = a + step
            result.append(.cubic(piece == count - 1 ? end : place(cos(b), sin(b)),
                                 control1: place(cos(a) - pull * sin(a), sin(a) + pull * cos(a)),
                                 control2: place(cos(b) + pull * sin(b), sin(b) - pull * cos(b))))
        }
    }

    // MARK: Numbers

    private mutating func pair(from origin: CGPoint) -> CGPoint? {
        guard let x = number(), let y = number() else { return nil }
        return CGPoint(x: origin.x + x, y: origin.y + y)
    }

    /// Numbers can touch: `a.5.5 0 01-1.2-3` has eight of them.
    private mutating func number() -> CGFloat? {
        guard skipSeparators() else { return nil }
        let first = index
        if text[index] == UInt8(ascii: "-") || text[index] == UInt8(ascii: "+") { index += 1 }
        var hasDot = false
        while index < text.count {
            let byte = text[index]
            if byte == UInt8(ascii: "."), !hasDot {
                hasDot = true
            } else if !(UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte) {
                break
            }
            index += 1
        }
        return Double(String(decoding: text[first..<index], as: UTF8.self)).map { CGFloat($0) }
    }

    private mutating func flag() -> Bool? {
        guard skipSeparators(), text[index] == UInt8(ascii: "0") || text[index] == UInt8(ascii: "1") else { return nil }
        index += 1
        return text[index - 1] == UInt8(ascii: "1")
    }

    /// False at the end of the text.
    private mutating func skipSeparators() -> Bool {
        while index < text.count, text[index] == UInt8(ascii: ",") || text[index] <= UInt8(ascii: " ") { index += 1 }
        return index < text.count
    }

    private func isLetter(_ byte: UInt8) -> Bool { byte >= UInt8(ascii: "A") }

    private func isClose(_ byte: UInt8?) -> Bool { byte == UInt8(ascii: "Z") || byte == UInt8(ascii: "z") }
}
