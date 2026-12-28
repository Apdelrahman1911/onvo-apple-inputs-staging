import Foundation

/// Permits for uploads. The file itself goes straight to the CDN, see `UploadTransfer`.
struct UploadsAPI: Sendable {
    let client: APIClient

    /// What a picture is for. The server decides sizes and crops from it.
    enum Kind: String, Codable, Sendable, CaseIterable {
        case avatar, header, story
        case messageMedia = "message_media"
        case replyMedia = "reply_media"
        case gameImage = "game_image"

        /// Larger files are refused.
        var maxBytes: Int {
            switch self {
            case .avatar: 2 << 20
            case .messageMedia, .replyMedia: 3 << 20
            case .header, .story, .gameImage: 6 << 20
            }
        }
    }

    struct Permit: Decodable, Sendable {
        /// Opens the CDN for one file. It must go nowhere else.
        let uploadToken: String
        let uploadId: String?
        let uploadUrl: String
        /// Seconds until the token ends.
        let ttl: Int
        let kind: String
    }

    /// The answer of the CDN, and of the status route while the file is being worked on.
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

    func permit(_ kind: Kind, size: Int, name: String = "upload.jpg", mime: String = "image/jpeg") async throws -> Permit {
        struct File: Encodable { let name: String; let size: Int; let mime: String }
        struct Body: Encodable { let kind: Kind; let file: File }
        return try await client.request(.post("uploads/permit", body: Body(
            kind: kind, file: File(name: name, size: size, mime: mime))))
    }

    func status(_ id: String) async throws -> Receipt {
        try await client.request(.get("uploads/status/\(id)"))
    }
}
