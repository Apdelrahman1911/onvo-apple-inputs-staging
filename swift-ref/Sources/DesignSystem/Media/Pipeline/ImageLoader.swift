import Foundation

/// Loads the bytes of pictures, from disk when they are there. An address never changes its
/// content (a new upload gets a new address), so the server is not asked again.
enum ImageLoader {
    struct Bytes: Sendable {
        let data: Data
        let isFromNetwork: Bool
    }

    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = diskCache
        config.requestCachePolicy = .returnCacheDataElseLoad
        config.timeoutIntervalForRequest = 20
        // Pictures appear by themselves once the connection is back.
        config.waitsForConnectivity = true
        config.timeoutIntervalForResource = 300
        // Pictures are public. No account may be recognized by the requests for them.
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        // Demo mode answers image requests from the app itself, like all other requests.
        if DemoMode.isActive {
            config.protocolClasses = [DemoURLProtocol.self] + (config.protocolClasses ?? [])
        }
        return URLSession(configuration: config)
    }()

    private static let diskCache = URLCache(memoryCapacity: 8 * 1024 * 1024, diskCapacity: 256 * 1024 * 1024,
                                            directory: URL.cachesDirectory.appending(path: "Pictures"))

    static func bytes(of url: URL) async throws -> Bytes {
        var request = URLRequest(url: url)
        if let cached = diskCache.cachedResponse(for: request), let data = try? validated(cached.data, cached.response) {
            return Bytes(data: data, isFromNetwork: false)
        }
        // The cache also keeps "not found" answers. A size that was still being made when it
        // was first asked for would stay missing for good, so those are not taken from it.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await session.data(for: request)
        return Bytes(data: try validated(data, response), isFromNetwork: true)
    }

    /// Drops bytes that turned out not to be a picture, so the next try gets new ones.
    static func forget(_ url: URL) {
        diskCache.removeCachedResponse(for: URLRequest(url: url))
    }

    /// Whose faces, chats and stories somebody saw is nobody's business after they left.
    static func forgetAll() { diskCache.removeAllCachedResponses() }

    private static func validated(_ data: Data, _ response: URLResponse) throws -> Data {
        // Inline `data:` addresses answer without a status.
        if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(status) {
            throw ImageError.status(status)
        }
        return data
    }
}
