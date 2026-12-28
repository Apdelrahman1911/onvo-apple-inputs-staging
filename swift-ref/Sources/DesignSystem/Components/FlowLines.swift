#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// How views of different widths fill lines, one after the other.
struct FlowLines {
    private struct Line {
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private var lines: [Line] = []
    private let spacing: CGFloat
    private let lineSpacing: CGFloat

    /// - Parameter measure: the size of one view in a width. Nil asks for its ideal size.
    init(count: Int, width: CGFloat, spacing: CGFloat, lineSpacing: CGFloat, measure: (Int, CGFloat?) -> CGSize) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
        var line = Line()
        for index in 0 ..< count {
            // One view may be wider than the whole line. It then gets the line to itself and wraps.
            let ideal = measure(index, nil)
            let size = ideal.width > width ? measure(index, width) : ideal
            if !line.sizes.isEmpty && line.width + spacing + size.width > width {
                lines.append(line)
                line = Line()
            }
            line.width += (line.sizes.isEmpty ? 0 : spacing) + size.width
            line.height = max(line.height, size.height)
            line.sizes.append(size)
        }
        if !line.sizes.isEmpty { lines.append(line) }
    }

    var size: CGSize {
        CGSize(width: lines.map(\.width).max() ?? 0,
               height: lines.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(lines.count - 1, 0)))
    }

    /// Where every view goes, in their order.
    /// - Parameter indent: where shorter lines go, from 0 for the start to 1 for the end.
    func frames(in bounds: CGRect, indent: CGFloat) -> [CGRect] {
        var frames: [CGRect] = []
        var y = bounds.minY
        for line in lines {
            var x = bounds.minX + (bounds.width - line.width) * indent
            for size in line.sizes {
                frames.append(CGRect(origin: CGPoint(x: x, y: y + (line.height - size.height) / 2), size: size))
                x += size.width + spacing
            }
            y += line.height + lineSpacing
        }
        return frames
    }
}
