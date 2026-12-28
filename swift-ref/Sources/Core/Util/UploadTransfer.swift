import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Uploads pictures. The parts that draw are in `MediaUploader.swift`.
enum MediaUploader {
    struct Uploaded: Sendable, Equatable {
        /// For the preview. A publish request takes `fileId`, which the server checks.
        let url: String
        let type: String
        /// Always there. Optional for the screens that pass it on as it is.
        let fileId: String?
        /// The crops by name: `profile_large`, `header_compact`, `story_thumb`, `game_card`.
        let variants: [String: String]
    }

    enum UploadError: LocalizedError, Equatable {
        case encodeFailed
        case tooLarge(maxBytes: Int)
        case cdnRejected(status: Int, body: String)
        case malformedResponse
        /// The CDN did not finish in time. Trying again is safe.
        case stillProcessing

        var errorDescription: String? {
            switch self {
            case .encodeFailed: "Could not read image."
            case .tooLarge(let bytes): "The image is larger than \(bytes >> 20) MB."
            case .cdnRejected(let status, let body): "Upload failed (\(status)): \(body.prefix(200))"
            case .malformedResponse: "CDN returned an unexpected response."
            case .stillProcessing: "The image is still processing. Please try again."
            }
        }
    }

    /// Uploads bytes that are encoded already. Cancelling the task stops the transfer.
    /// `progress` goes from 0 to 1 and arrives on any thread.
    static func upload(data: Data, mime: String = "image/jpeg", kind: UploadsAPI.Kind, uploads: UploadsAPI,
                       progress: (@Sendable (Double) -> Void)? = nil) async throws -> Uploaded {
        guard data.count <= kind.maxBytes else { throw UploadError.tooLarge(maxBytes: kind.maxBytes) }
        let name = "upload." + (mime.split(separator: "/").last.map { $0 == "jpeg" ? "jpg" : String($0) } ?? "jpg")
        let permit = try await uploads.permit(kind, size: data.count, name: name, mime: mime)
        let transfer = try UploadTransfer(permit: permit, kind: kind)
        var receipt = try await transfer.send(data, name: name, mime: mime, progress: progress)
        if receipt == nil { receipt = try await finished(permit, uploads) }
        guard let receipt, receipt.success != false, let url = receipt.url, let file = receipt.fileId else {
            throw UploadError.malformedResponse
        }
        let variants = (receipt.variants ?? []).map { ($0.variant, $0.url) }
        return Uploaded(url: url, type: mime, fileId: file, variants: Dictionary(variants) { first, _ in first })
    }

    /// Asks until the CDN has made the crops, for half a minute at most.
    private static func finished(_ permit: UploadsAPI.Permit, _ uploads: UploadsAPI) async throws -> UploadsAPI.Receipt {
        guard let id = permit.uploadId else { throw UploadError.malformedResponse }
        for _ in 0..<20 {
            try await Task.sleep(nanoseconds: 1_500_000_000)
            do {
                let receipt = try await uploads.status(id)
                if receipt.ready == true { return receipt }
            } catch let error as APIError where error.isOffline || error.httpStatus >= 500 {
                continue // The file has arrived. One lost question must not cost it.
            }
        }
        throw UploadError.stillProcessing
    }
}

/// Sends one file with one permit.
struct UploadTransfer: Sendable {
    private let url: URL
    private let token: String

    init(permit: UploadsAPI.Permit, kind: UploadsAPI.Kind) throws {
        guard permit.kind == kind.rawValue, let url = URL(string: permit.uploadUrl), Self.isTrusted(url) else {
            throw MediaUploader.UploadError.malformedResponse
        }
        self.url = url
        token = permit.uploadToken
    }

    /// The token must reach the CDN and nobody else, also when the address was tampered with.
    static func isTrusted(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), url.user == nil, url.password == nil else { return false }
        #if DEBUG
        // A server on this computer stands in for the CDN during development.
        if url.scheme == "http", host == "127.0.0.1" || host == "localhost" { return true }
        #endif
        return url.scheme == "https" && url.port == nil && (host == "cdn.oblien.com" || host.hasSuffix(".cdn.oblien.com"))
    }

    /// Nil when the CDN took the file and still works on it.
    func send(_ data: Data, name: String, mime: String,
              progress: (@Sendable (Double) -> Void)?) async throws -> UploadsAPI.Receipt? {
        let boundary = "onvo-\(UUID().uuidString)"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let answer: Data, response: URLResponse
        do {
            (answer, response) = try await URLSession.shared.upload(
                for: request, from: Self.form(data, name: name, mime: mime, boundary: boundary),
                delegate: TransferWatcher(progress: progress))
        } catch {
            // The same errors as every other request, so screens tell "offline" from "cancelled".
            try Task.checkCancellation()
            throw APIError.transport(error)
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw MediaUploader.UploadError.cdnRejected(status: status, body: String(decoding: answer, as: UTF8.self))
        }
        progress?(1)
        return status == 202 ? nil : try Self.receipt(answer)
    }

    /// The CDN puts the receipt at the top or below `data`. Nil when there is no file id yet.
    static func receipt(_ data: Data) throws -> UploadsAPI.Receipt? {
        struct Wrapped: Decodable { let data: UploadsAPI.Receipt? }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let plain = try? decoder.decode(UploadsAPI.Receipt.self, from: data), plain.success != false else {
            throw MediaUploader.UploadError.malformedResponse
        }
        let receipt = plain.url == nil ? (try? decoder.decode(Wrapped.self, from: data))?.data ?? plain : plain
        return receipt.fileId == nil || receipt.ready == false ? nil : receipt
    }

    static func form(_ data: Data, name: String, mime: String, boundary: String) -> Data {
        var form = Data("--\(boundary)\r\n".utf8)
        form.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\n".utf8))
        form.append(Data("Content-Type: \(mime)\r\n\r\n".utf8))
        form.append(data)
        form.append(Data("\r\n--\(boundary)--\r\n".utf8))
        return form
    }
}

/// Reports progress and refuses redirects, which would carry the token to another host.
private final class TransferWatcher: NSObject, URLSessionTaskDelegate, Sendable {
    private let progress: (@Sendable (Double) -> Void)?

    init(progress: (@Sendable (Double) -> Void)?) { self.progress = progress }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        progress?(min(1, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
