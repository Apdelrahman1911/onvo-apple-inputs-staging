import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import OnvoPlay

extension GameCDN {
    /// Apart from everything else the app loads: no cookies, no cache, none of the app's headers.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        // Silence between two packets, and one piece of up to 32 MiB on a slow connection.
        config.timeoutIntervalForRequest = 120
        config.timeoutIntervalForResource = 900
        #if !canImport(FoundationNetworking)
        config.waitsForConnectivity = false
        #endif
        if DemoMode.isActive { config.protocolClasses = [DemoURLProtocol.self] }
        return URLSession(configuration: config)
    }()

    static let live: Exchange = { request, body, progress in
        let watcher = PieceWatcher(progress)
        let (data, response) = if let body {
            try await session.upload(for: request, from: body, delegate: watcher)
        } else {
            try await session.data(for: request, delegate: watcher)
        }
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http.statusCode)
    }
}

/// Reports progress and refuses redirects, which would carry the token to another host.
private final class PieceWatcher: NSObject, URLSessionTaskDelegate, Sendable {
    private let progress: @Sendable (Int) -> Void

    init(_ progress: @escaping @Sendable (Int) -> Void) { self.progress = progress }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        progress(Int(totalBytesSent))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping RedirectAnswer) {
        completionHandler(nil)
    }
}
