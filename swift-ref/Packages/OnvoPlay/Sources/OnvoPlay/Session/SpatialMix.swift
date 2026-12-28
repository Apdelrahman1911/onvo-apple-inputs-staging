import Foundation

/// Voice that fades with distance, with the same curve as the browser player.
public enum SpatialMix {
    /// Volume of one speaker between 0 and 1. A speaker without a position is silent;
    /// without the listener's own position nothing changes, which is nil.
    public static func volume(from listener: [Double]?, to speaker: [Double]?, range: Double) -> Double? {
        guard range > 0, isPosition(listener), let listener else { return nil }
        guard isPosition(speaker), let speaker else { return 0 }
        let dx = speaker[0] - listener[0]
        let dy = speaker[1] - listener[1]
        let dz = (speaker.count > 2 ? speaker[2] : 0) - (listener.count > 2 ? listener[2] : 0)
        let x = min(1, (dx * dx + dy * dy + dz * dz).squareRoot() / range)
        return 1 - x * x * (3 - 2 * x)
    }

    private static func isPosition(_ point: [Double]?) -> Bool {
        guard let point else { return false }
        return (point.count == 2 || point.count == 3) && point.allSatisfy(\.isFinite)
    }
}
