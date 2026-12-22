import Foundation
import UIKit

/// Presigned-upload client for images. The API mints a JWT permit; the CDN
/// verifies it locally, saves the file, and returns the canonical URL. Every
/// picker/composer/avatar sheet uploads through this one seam so kind-specific
/// policy (variants, size, tenant) lives in the API's permit issuer, not on
/// device.
///
/// Failure surfaces as a thrown error — callers already have a try/catch that
/// toasts a user-facing message.
enum MediaUploader {
    struct Uploaded: Sendable {
        /// CDN URL to render immediately (the permit's primary variant —
        /// `profile` for avatars, `story` for stories, etc.). Fine for a
        /// local preview but do NOT persist this in your `sendXxx()` call
        /// — send `fileId` upstream so the API can validate + resolve.
        let url: String
        let type: String
        /// Oblien file id — the piece the API needs to authoritatively
        /// look up the record (namespace + kind match, variant URLs).
        /// Non-optional in practice; typed String? only to defend against
        /// an old CDN response shape.
        let fileId: String?
        /// All CDN-produced variants keyed by name (`profile`,
        /// `profile_large`, `medium`, `story`, `story_thumb`). Empty for
        /// kinds with no variants. Rarely used on iOS — the API DTOs now
        /// carry the URL companions (`avatar_url_large`, etc.) directly.
        let variants: [String: String]
    }

    enum UploadError: LocalizedError {
        case encodeFailed
        case cdnRejected(status: Int, body: String)
        case malformedResponse

        var errorDescription: String? {
            switch self {
            case .encodeFailed: return "Could not read image."
            case .cdnRejected(let status, let body):
                return "Upload failed (\(status)): \(body.prefix(200))"
            case .malformedResponse: return "CDN returned an unexpected response."
            }
        }
    }

    /// Upload `image` as `kind`, returning the CDN URL to store in the DB.
    /// `api` is the shared `OnvoAPI` (grab it from `AppModel.api`).
    ///
    /// `maxDimension` and `quality` govern the local downscale before upload —
    /// stories default larger than avatars/composer media. Defaults preserve
    /// the behaviour of the old base64 stopgap so composer previews look the
    /// same as before.
    static func upload(
        image: UIImage,
        kind: UploadsAPI.Kind,
        api: OnvoAPI,
        maxDimension: CGFloat? = nil,
        quality: CGFloat? = nil,
    ) async throws -> Uploaded {
        let dim: CGFloat = maxDimension ?? defaultMaxDimension(for: kind)
        let q: CGFloat = quality ?? defaultQuality(for: kind)

        guard let data = image.downscaledJPEGData(maxDimension: dim, quality: q) else {
            throw UploadError.encodeFailed
        }

        let permit = try await api.uploads.permit(kind, size: data.count)
        let result = try await postToCDN(data: data, mime: "image/jpeg", permit: permit, uploads: api.uploads)
        return Uploaded(
            url: result.url,
            type: "image/jpeg",
            fileId: result.fileId,
            variants: result.variants,
        )
    }

    private static func defaultMaxDimension(for kind: UploadsAPI.Kind) -> CGFloat {
        switch kind {
        case .avatar: return 512     // API generates 192×192 and 512×512 crops
        case .story: return 1440     // near-original, fullscreen viewer
        case .messageMedia, .replyMedia: return 1280
        }
    }

    private static func defaultQuality(for kind: UploadsAPI.Kind) -> CGFloat {
        switch kind {
        case .avatar: return 0.85
        case .story: return 0.85
        case .messageMedia, .replyMedia: return 0.72
        }
    }

    /// Multipart POST to the CDN. Auth is the presigned JWT — the CDN verifies
    /// it locally and returns `{ file_id, url, variants, ... }` on success.
    /// We return the pieces the caller actually needs: `url` for a local
    /// preview and `fileId` for the write upstream (the API resolves it
    /// against Oblien server-side for a stronger namespace + kind check
    /// than we could do here on device).
    private static func postToCDN(
        data: Data,
        mime: String,
        permit: UploadsAPI.Permit,
        uploads: UploadsAPI,
    ) async throws -> (url: String, fileId: String?, variants: [String: String]) {
        guard let url = URL(string: permit.uploadUrl), url.scheme == "https", url.host != nil else {
            throw UploadError.malformedResponse
        }
        let boundary = "onvo-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("Bearer \(permit.uploadToken)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = buildMultipart(boundary: boundary, data: data, mime: mime, filename: "upload.jpg")

        let (respData, response) = try await URLSession.shared.data(for: req)
        let http = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(http) else {
            let body = String(data: respData, encoding: .utf8) ?? ""
            throw UploadError.cdnRejected(status: http, body: body)
        }

        let decoded: UploadsAPI.Receipt
        if http == 202, let id = permit.uploadId {
            var receipt: UploadsAPI.Receipt?
            for _ in 0..<20 {
                try await Task.sleep(nanoseconds: 1_500_000_000)
                let status = try await uploads.status(id)
                if status.ready == true {
                    receipt = status
                    break
                }
            }
            guard let receipt else { throw UploadError.malformedResponse }
            decoded = receipt
        } else {
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            struct Response: Decodable { let data: UploadsAPI.Receipt?; let success: Bool? }
            let response = try decoder.decode(Response.self, from: respData)
            guard response.success != false else { throw UploadError.malformedResponse }
            decoded = try response.data ?? decoder.decode(UploadsAPI.Receipt.self, from: respData)
        }
        guard decoded.success != false, let out = decoded.url else { throw UploadError.malformedResponse }
        var variantMap: [String: String] = [:]
        for v in decoded.variants ?? [] {
            variantMap[v.variant] = v.url
        }
        return (url: out, fileId: decoded.fileId, variants: variantMap)
    }

    private static func buildMultipart(boundary: String, data: Data, mime: String, filename: String) -> Data {
        var out = Data()
        let prefix = "--\(boundary)\r\n"
            + "Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n"
            + "Content-Type: \(mime)\r\n\r\n"
        out.append(prefix.data(using: .utf8)!)
        out.append(data)
        out.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        return out
    }
}

extension UIImage {
    /// Downscale + JPEG-encode to raw Data. Same math as the old data-URL
    /// stopgap but stops one step short so the caller can multipart it.
    fileprivate func downscaledJPEGData(maxDimension: CGFloat = 1280, quality: CGFloat = 0.72) -> Data? {
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in draw(in: CGRect(origin: .zero, size: target)) }
        return resized.jpegData(compressionQuality: quality)
    }
}
