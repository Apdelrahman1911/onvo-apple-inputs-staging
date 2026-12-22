import Foundation

enum RelativeTime {
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func date(from string: String) -> Date? {
        if string.isEmpty { return nil }
        return iso.date(from: string) ?? isoPlain.date(from: string)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("jmm"); return f
    }()
    private static let fullDateFormatter: DateFormatter = {
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate("MMMdyyyy"); return f
    }()

    /// Full timestamp for a focused post, X-style: "3:42 PM · Jun 18, 2026".
    static func full(_ string: String) -> String {
        guard let date = date(from: string) else { return "" }
        return timeFormatter.string(from: date) + " · " + fullDateFormatter.string(from: date)
    }

    /// Compact relative label — always relative, never an absolute date. The
    /// grammar matches X/Threads/most modern socials so a post is legible at
    /// a glance regardless of how old it is.
    ///
    ///   < 1 minute   → "now"
    ///   < 1 hour     → "Nm"   (e.g. "5m")
    ///   < 1 day      → "Nh"   (e.g. "20h")
    ///   < 30 days    → "Nd"   (e.g. "3d")
    ///   < 12 months  → "Nmo"  (e.g. "1mo")
    ///   ≥ 12 months  → "Ny"   (e.g. "2y")
    static func short(_ string: String, now: Date = Date()) -> String {
        guard let date = date(from: string) else { return "" }
        let seconds = now.timeIntervalSince(date)
        if seconds < 60 { return "now" }
        if seconds < 3600 { return "\(Int(seconds / 60))m" }
        if seconds < 86_400 { return "\(Int(seconds / 3600))h" }
        if seconds < 2_592_000 { return "\(Int(seconds / 86_400))d" }        // < 30 days
        if seconds < 31_536_000 { return "\(Int(seconds / 2_592_000))mo" }   // < 365 days
        return "\(Int(seconds / 31_536_000))y"
    }
}
