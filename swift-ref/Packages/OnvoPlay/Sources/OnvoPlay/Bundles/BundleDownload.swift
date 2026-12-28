import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One plain GET for a public file: no cookies, credentials or cache, no redirects,
/// and a limit on the decoded bytes that holds while they arrive.
final class BundleDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    /// How a download may use the network.
    struct Rules {
        /// Seconds without a new byte before the download counts as failed.
        var patience: TimeInterval
        /// Nobody waits for it, so it may not cost anything, also when the phone leaves the Wi-Fi halfway.
        var isAhead = false
    }

    // Everything mutable is set before the task starts and then only touched on the delegate queue.
    private let limit: Int
    /// Bytes that an earlier connection brought. This one only asks for the rest.
    private let start: Int
    private let progress: @Sendable (Double) -> Void
    private let take: (Data) throws -> Void
    private var continuation: CheckedContinuation<Void, any Error>?
    private var received = 0

    private init(limit: Int, start: Int, progress: @escaping @Sendable (Double) -> Void, take: @escaping (Data) throws -> Void) {
        self.limit = limit
        self.start = start
        self.progress = progress
        self.take = take
    }

    /// A small file, in memory.
    static func fetch(_ url: URL, limit: Int, rules: Rules,
                      progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> Data {
        // Written by the delegate, read after its last call.
        nonisolated(unsafe) var data = Data()
        try await run(url, limit: limit, rules: rules, progress: progress) { data.append($0) }
        return data
    }

    /// A large file, straight to the disk. The system cuts connections when the person changes
    /// to another app or network, so what has arrived is kept and only the rest is asked for again.
    /// - Returns: its SHA-256.
    static func fetch(_ url: URL, to file: WritableFile, limit: Int, rules: Rules,
                      progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        nonisolated(unsafe) var digest = SHA256Hasher()
        nonisolated(unsafe) let file = file
        while true {
            let start = file.count
            do {
                try await run(url, limit: limit, start: start, rules: rules, progress: progress) { chunk in
                    try file.write(chunk)
                    digest.update(chunk)
                }
                return digest.finalize()
            } catch let error as PlayError {
                // Without a status it was the connection, not the server. One that brought next to
                // nothing would not do better the next time.
                let isCut = [.offline, .timeout, PlayError("unavailable")].contains(error)
                guard isCut, file.count - start >= leastGain else { throw error }
            }
        }
    }

    /// Bytes a connection has to bring before another one is worth it.
    private static let leastGain = 256 << 10

    private static func run(_ url: URL, limit: Int, start: Int = 0, rules: Rules, progress: @escaping @Sendable (Double) -> Void,
                            take: @escaping (Data) throws -> Void) async throws {
        let download = BundleDownload(limit: limit, start: start, progress: progress, take: take)
        let session = URLSession(configuration: configuration(rules), delegate: download, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        if start > 0 { request.setValue("bytes=\(start)-", forHTTPHeaderField: "Range") }
        let task = session.dataTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                download.continuation = continuation
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    private static func configuration(_ rules: Rules) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = rules.patience
        #if !canImport(FoundationNetworking)
        configuration.allowsExpensiveNetworkAccess = !rules.isAhead
        configuration.allowsConstrainedNetworkAccess = !rules.isAhead
        #endif
        return configuration
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
        refuse(task, PlayError("missing", status: response.statusCode))
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        let answer = response as? HTTPURLResponse, status = answer?.statusCode ?? 0
        if !(200 ..< 300).contains(status) {
            refuse(dataTask, PlayError(status >= 500 || status == 429 ? "unavailable" : "missing", status: status))
        } else if start > 0, answer?.value(forHTTPHeaderField: "Content-Range")?.hasPrefix("bytes \(start)-") != true {
            // The whole file again, which does not belong behind what is there.
            refuse(dataTask, PlayError("unavailable"))
        } else if response.expectedContentLength > Int64(limit - start) {
            refuse(dataTask, PlayError("too_large"))
        }
        completionHandler(continuation == nil ? .cancel : .allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard continuation != nil else { return }
        guard start + received + data.count <= limit else { return refuse(dataTask, PlayError("too_large")) }
        received += data.count
        do { try take(data) } catch { return refuse(dataTask, error) }
        // The length is that of the bytes on the wire, which a compressed answer has fewer of.
        // Foundation on Linux does not count those.
        let expected = dataTask.response?.expectedContentLength ?? -1
        let count = dataTask.countOfBytesReceived > 0 ? dataTask.countOfBytesReceived : Int64(received)
        if expected > 0 { progress(min(1, Double(Int64(start) + count) / Double(Int64(start) + expected))) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        finish(error.map { .failure(Self.playError($0)) } ?? .success(()))
    }

    private func refuse(_ task: URLSessionTask, _ error: any Error) {
        finish(.failure(error))
        task.cancel()
    }

    /// The first outcome counts. What the connection still does afterwards does not matter.
    private func finish(_ result: Result<Void, any Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }

    private static func playError(_ error: any Error) -> PlayError {
        switch (error as? URLError)?.code {
        case .cancelled: .cancelled
        case .timedOut: .timeout
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
             .dataNotAllowed, .internationalRoamingOff, .callIsActive: .offline
        default: PlayError("unavailable")
        }
    }
}
