import UIKit
import os

/// Loads, decodes and keeps pictures for every view of the app.
///
/// Memory first, then disk, then the network. Views that ask for the same picture share one
/// download and one decode. Work stops when nobody waits for it any more.
final class ImagePipeline: @unchecked Sendable {
    static let shared = ImagePipeline()

    struct Result: @unchecked Sendable {
        let image: UIImage
        /// Only pictures that had to be downloaded fade in.
        let isFromNetwork: Bool
    }

    private let downloads = SharedWork<URL, ImageLoader.Bytes>()
    private let pictures = SharedWork<ImageRequest, Result>()
    private let failures = ImageFailures()
    private let log = Logger(subsystem: "me.onvo.app", category: "images")

    /// Decoding has its own threads: it would block the ones Swift tasks share.
    private let decoding: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 3
        queue.qualityOfService = .userInitiated
        return queue
    }()

    func image(for request: ImageRequest) async throws -> Result {
        if let hit = ImageCache.shared.hit(for: request), hit.isSharp {
            return Result(image: hit.image, isFromNetwork: false)
        }
        return try await pictures.value(for: request) { try await self.load(request) }
    }

    /// The file as it was uploaded, for sharing and saving.
    func data(for url: URL) async throws -> Data {
        try await downloads.value(for: url) { try await ImageLoader.bytes(of: url) }.data
    }

    /// The end of a login. What the next person looks at is loaded again.
    func forgetAll() {
        ImageLoader.forgetAll()
        ImageCache.shared.empty()
    }

    /// How long a view waits before it asks for a failed picture again. Nil when it should give up.
    func retryDelay(for url: URL) -> TimeInterval? { failures.retryDelay(for: url) }

    private func load(_ request: ImageRequest) async throws -> Result {
        let rendition = MediaURL.rendition(of: request.url, for: request.target)
        if rendition != request.url {
            do {
                return try await load(rendition, for: request, isLast: false)
            } catch where !Task.isCancelled {
                // Old uploads lack some sizes. The address from the API always exists.
            }
        }
        return try await load(request.url, for: request, isLast: true)
    }

    private func load(_ url: URL, for request: ImageRequest, isLast: Bool) async throws -> Result {
        guard !failures.isResting(url) else { throw ImageError.resting }
        do {
            let bytes = try await downloads.value(for: url) { try await ImageLoader.bytes(of: url) }
            var decoded = try await decode(bytes.data, for: request.target)
            // A small size decoded in full can still be followed by a larger one.
            decoded.isFullSize = decoded.isFullSize && (isLast || url == MediaURL.identity(of: url))
            ImageCache.shared.insert(decoded, for: request.url)
            failures.forget(url)
            return Result(image: decoded.image, isFromNetwork: bytes.isFromNetwork)
        } catch {
            if !Task.isCancelled {
                failures.record(error, for: url)
                if case ImageError.unreadable = error { ImageLoader.forget(url) }
                // No address in the log: it can tell who was looked at.
                log.notice("Picture failed: \(Self.summary(of: error), privacy: .public)")
            }
            throw error
        }
    }

    private func decode(_ data: Data, for target: ImageTarget) async throws -> DecodedImage {
        let operation = DecodeOperation(data: data, target: target)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                // Also runs for an operation that was cancelled before its turn.
                operation.completionBlock = { continuation.resume(with: operation.result) }
                decoding.addOperation(operation)
            }
        } onCancel: {
            operation.cancel()
        }
    }

    private static func summary(of error: Error) -> String {
        switch error {
        case let error as ImageError: "\(error)"
        case let error as URLError: "network \(error.code.rawValue)"
        default: "other"
        }
    }
}

private final class DecodeOperation: Operation, @unchecked Sendable {
    private let data: Data
    private let target: ImageTarget
    private(set) var result: Swift.Result<DecodedImage, Error> = .failure(CancellationError())

    init(data: Data, target: ImageTarget) {
        self.data = data
        self.target = target
    }

    override func main() {
        // Core Graphics leaves large autoreleased buffers behind.
        result = autoreleasepool { Swift.Result { try ImageDecoder.decode(data, for: target) } }
    }
}
