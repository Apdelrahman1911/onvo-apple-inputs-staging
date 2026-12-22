import Foundation

/// Presigned-upload permits from the onvo API. The API mints a short-lived
/// JWT the client hands directly to the CDN (`cdn.oblien.com`) — no bearer
/// forwarding, no per-upload API roundtrip on the CDN side.
struct UploadsAPI: Sendable {
    let client: APIClient

    /// The upload categories the API understands. Keep in sync with
    /// `apps/api/src/modules/uploads/uploads.service.ts::UploadKind`.
    enum Kind: String, Sendable, Encodable {
        case avatar
        case story
        case messageMedia = "message_media"
        case replyMedia = "reply_media"
    }

    struct Permit: Decodable, Sendable {
        let uploadToken: String
        let uploadId: String?
        let uploadUrl: String
        let ttl: Int
        let kind: String
    }

    private struct File: Encodable { let name: String; let size: Int; let mime: String }
    private struct Body: Encodable { let kind: String; let file: File }

    struct Receipt: Decodable, Sendable {
        let ready: Bool?
        let success: Bool?
        let url: String?
        let fileId: String?
        let variants: [Variant]?
        struct Variant: Decodable, Sendable {
            let variant: String
            let url: String
        }
    }

    func permit(_ kind: Kind, size: Int) async throws -> Permit {
        let file = File(name: "upload.jpg", size: size, mime: "image/jpeg")
        return try await client.request(.post("uploads/permit", body: Body(kind: kind.rawValue, file: file)))
    }

    func status(_ id: String) async throws -> Receipt {
        try await client.request(.get("uploads/status/\(id)"))
    }
}
