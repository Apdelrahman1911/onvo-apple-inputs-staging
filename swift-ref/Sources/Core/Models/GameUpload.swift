import Foundation
import OnvoPlay

/// What the server wants to know about an archive before and after it is sent.
struct GameDeclaration: Encodable, Sendable {
    let files: [GameArchive.File]
    let size: Int
    let sha256: String
    let key_sha256: String

    init(_ package: PackedGame) {
        files = package.files
        size = package.size
        sha256 = package.sha256
        key_sha256 = package.keySHA256
    }
}

/// Lets one archive onto the CDN. The token is a secret: it stays in memory, goes to the CDN
/// only, and does not describe itself in a log or a debugger.
struct GameUploadPermit: Decodable, Sendable, CustomStringConvertible, CustomReflectable {
    let uploadId: String
    let uploadToken: String
    let uploadUrl: String

    var description: String { "GameUploadPermit" }
    var customMirror: Mirror { Mirror(self, children: [:]) }
}

/// An archive that has arrived, with the key that opens it.
struct FinishedGameUpload: Encodable, Sendable {
    struct Receipt: Encodable, Sendable {
        let declaration: GameDeclaration
        let id: String
        let key: String

        private enum CodingKeys: String, CodingKey { case upload_id, key }

        func encode(to encoder: Encoder) throws {
            try declaration.encode(to: encoder)
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(id, forKey: .upload_id)
            try c.encode(key, forKey: .key)
        }
    }

    let upload: Receipt
}

/// All files of a game in one request, as servers that do not know archives take them.
enum GameUpload: Encodable, Sendable, Equatable {
    struct Asset: Encodable, Sendable, Equatable {
        let path: String
        /// Travels as base64.
        let data: Data
    }

    case website(html: String, assets: [Asset])
    case script(String)

    private enum CodingKeys: String, CodingKey { case html, assets, bundle }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .website(let html, let assets):
            try c.encode(html, forKey: .html)
            try c.encode(assets, forKey: .assets)
        case .script(let bundle):
            try c.encode(bundle, forKey: .bundle)
        }
    }
}
