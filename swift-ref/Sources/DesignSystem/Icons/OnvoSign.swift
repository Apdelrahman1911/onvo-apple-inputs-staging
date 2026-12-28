import SwiftUI

/// The sign of ONVO as a shape, on its canvas of 81 by 42.
struct OnvoSign: Shape {
    private static let drawing = Path(SVGPath("M11 36H20L36.8 59.8L50.65 38.5A20 20 0 1 1 51.5 61.9L56.8 56.6A12.6 12.6 0 1 0 56.8 42.6L39.5 69H34ZM32 30H40V38H32Z")?.steps ?? [])

    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }

    func path(in rect: CGRect) -> Path {
        let scale = rect.width / 81
        return Self.drawing.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale).translatedBy(x: -8.75, y: -29))
    }
}
