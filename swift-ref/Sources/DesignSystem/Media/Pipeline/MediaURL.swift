import Foundation

/// Turns media addresses from API responses into URLs, and knows which sizes the CDN keeps.
enum MediaURL {
    /// Addresses are absolute, inline (`data:`) or relative to the web origin, such as `/mark.svg`.
    static func resolve(_ raw: String?, base: URL = OnvoConfig.webBaseURL) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty,
              let url = URL(string: raw, relativeTo: base)?.absoluteURL,
              let scheme = url.scheme?.lowercased(), ["https", "http", "data"].contains(scheme)
        else { return nil }
        return url
    }

    /// The stored size that is just large enough for `target`, or the URL itself.
    static func rendition(of url: URL, for target: ImageTarget) -> URL {
        guard let family = family(of: url), let largest = family.last else { return url }
        let best = family.first { target.isCovered(byWidth: $0.width, height: $0.height) } ?? largest
        return url.replacingFolder(with: best.folder)
    }

    /// One name for all stored sizes of the same picture, so the memory cache can offer
    /// the small one while the large one loads.
    static func identity(of url: URL) -> URL {
        family(of: url)?.last.map { url.replacingFolder(with: $0.folder) } ?? url
    }

    // MARK: Renditions

    /// The CDN names a size with the folder that holds the file: `…/game_full/<file>.webp`.
    private struct Rendition {
        let folder: String
        let width: Int
        let height: Int
    }

    /// Sizes with the same framing, smallest first. They match `variantsFor` in the API's
    /// upload service. Story thumbnails are missing on purpose: they are cropped differently.
    private static let families: [[Rendition]] = [
        [Rendition(folder: "game_thumb", width: 480, height: 270),
         Rendition(folder: "game_card", width: 896, height: 504),
         Rendition(folder: "game_full", width: 1600, height: 900)],
        [Rendition(folder: "header_compact", width: 880, height: 264),
         Rendition(folder: "header", width: 1920, height: 576)],
        [Rendition(folder: "profile", width: 192, height: 192),
         Rendition(folder: "profile_large", width: 1024, height: 1024)],
    ]

    private static func family(of url: URL) -> [Rendition]? {
        guard url.scheme?.hasPrefix("http") == true else { return nil }
        let folder = url.deletingLastPathComponent().lastPathComponent
        return families.first { $0.contains { $0.folder == folder } }
    }
}

private extension URL {
    /// Replaces the folder that holds the file. Everything else, the query too, stays as it is.
    func replacingFolder(with name: String) -> URL {
        guard var parts = URLComponents(url: self, resolvingAgainstBaseURL: true) else { return self }
        var path = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard path.count >= 2 else { return self }
        path[path.count - 2] = name
        parts.percentEncodedPath = path.joined(separator: "/")
        return parts.url ?? self
    }
}
