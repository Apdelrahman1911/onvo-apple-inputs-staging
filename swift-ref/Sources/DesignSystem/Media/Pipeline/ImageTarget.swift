import Foundation

/// The pixels a picture has to fill on screen. Decoding stops there: a 1600-pixel cover in
/// a 120-point cell takes 5.5 MB at full size and 0.3 MB at the size that is shown.
struct ImageTarget: Hashable, Sendable {
    enum Mode: Sendable { case fill, fit }

    let width: Int
    let height: Int
    let mode: Mode

    /// Nil until the view has a size.
    init?(size: CGSize, scale: CGFloat, mode: Mode = .fill) {
        guard size.width >= 1, size.height >= 1, size.width.isFinite, size.height.isFinite else { return nil }
        width = Self.step(size.width * scale)
        height = Self.step(size.height * scale)
        self.mode = mode
    }

    private init(longestSide: Int) {
        width = longestSide
        height = longestSide
        mode = .fit
    }

    /// For zooming in, and for callers that do not know their size. Larger pictures are
    /// scaled down, so no upload can exhaust the memory of the device.
    static let detail = ImageTarget(longestSide: 2560)

    /// Filling a small space with a very long strip would decode all of the strip.
    static let longestAllowed = 4096

    /// Nearby sizes share one decoded image, so a cell that grows during a transition
    /// does not start a new load with every frame.
    private static func step(_ pixels: CGFloat) -> Int {
        let value = min(Int(pixels.rounded(.up)), detail.width)
        let step = value <= 512 ? 64 : value <= 1024 ? 128 : 256
        return (value + step - 1) / step * step
    }

    /// Whether a picture of this size looks sharp here. Enlarging by a tenth is not visible.
    func isCovered(byWidth width: Int, height: Int) -> Bool {
        scale(forWidth: width, height: height) <= 1.1
    }

    /// The longest side to decode a picture to. Pictures are never enlarged.
    func longestSide(forWidth width: Int, height: Int) -> Int {
        let scale = min(scale(forWidth: width, height: height), 1)
        return min(max(1, Int((Double(max(width, height)) * scale).rounded(.up))), Self.longestAllowed)
    }

    private func scale(forWidth width: Int, height: Int) -> Double {
        guard width > 0, height > 0 else { return 1 }
        let horizontal = Double(self.width) / Double(width), vertical = Double(self.height) / Double(height)
        return mode == .fill ? max(horizontal, vertical) : min(horizontal, vertical)
    }
}

/// One picture at one size. Equal requests share their download, their decoding and the result.
struct ImageRequest: Hashable, Sendable {
    let url: URL
    let target: ImageTarget
}
