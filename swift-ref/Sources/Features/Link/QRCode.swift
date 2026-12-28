import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// The code of an address with the ONVO mark in the middle. Always dark on white, because
/// many cameras do not read the opposite.
enum QRCode {
    /// Empty modules that a code needs around itself.
    private static let quiet = 4
    /// Level H repairs almost a third of the code. The mark covers four percent.
    private static let markShare: CGFloat = 0.2

    /// - Parameter side: in pixels, quiet zone included.
    @MainActor
    static func image(for url: URL, side: CGFloat = 1024) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(url.absoluteString.utf8)
        filter.correctionLevel = "H"
        // One pixel for each module.
        guard let output = filter.outputImage,
              let modules = CIContext().createCGImage(output, from: output.extent) else { return nil }
        // Whole pixels keep every edge sharp.
        let module = (side / CGFloat(modules.width + quiet * 2)).rounded(.down)
        guard module >= 1 else { return nil }
        let width = module * CGFloat(modules.width)
        let origin = ((side - width) / 2).rounded(.down)
        let area = CGRect(x: origin, y: origin, width: width, height: width)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { canvas in
            UIColor.white.setFill()
            canvas.fill(CGRect(x: 0, y: 0, width: side, height: side))
            canvas.cgContext.interpolationQuality = .none
            UIImage(cgImage: modules).draw(in: area)
            canvas.cgContext.interpolationQuality = .high
            let size = width * markShare
            mark(size)?.draw(in: CGRect(x: area.midX - size / 2, y: area.midY - size / 2, width: size, height: size))
        }
    }

    @MainActor
    private static func mark(_ size: CGFloat) -> UIImage? {
        let shapes = BadgeShape.layers(of: .onvo)
        let view = ZStack {
            Circle().fill(.white)
            ForEach(Array(shapes.enumerated()), id: \.offset) { index, shape in
                shape.fill(index == 0 ? OnvoColor.onAction : OnvoColor.lemon, style: FillStyle(eoFill: true))
            }
            .padding(size * 0.06)
        }
        .frame(width: size, height: size)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        return renderer.uiImage
    }
}
