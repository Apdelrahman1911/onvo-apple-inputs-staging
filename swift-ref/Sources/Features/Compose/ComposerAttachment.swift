import SwiftUI
import UIKit

/// The one thing a post carries besides its text.
enum ComposerAttachment: Equatable {
    case photo(UIImage)
    case game(GameRef)
    case catalog(CatalogPick)

    var isGame: Bool {
        if case .game = self { return true }
        return false
    }

    /// What its colors come from.
    struct Art {
        let id: String
        var address: String?
        var image: UIImage?
        var title: String?
    }

    var art: Art {
        switch self {
        case .photo(let photo): Art(id: "photo-\(ObjectIdentifier(photo).hashValue)", image: photo)
        case .game(let game): Art(id: game.id, address: game.image, title: game.title ?? game.id)
        case .catalog(let pick): Art(id: pick.id, address: pick.picture)
        }
    }

    static func == (a: ComposerAttachment, b: ComposerAttachment) -> Bool {
        switch (a, b) {
        case (.photo(let a), .photo(let b)): a === b
        case (.game(let a), .game(let b)): a == b
        case (.catalog(let a), .catalog(let b)): a == b
        default: false
        }
    }
}

/// Posts show photos upright, four by five, and the server keeps no more than this.
enum PostPhotoSize {
    static let aspect: CGFloat = 4 / 5
    static let longestSide: CGFloat = 1280
    static let cropWidth = longestSide * aspect
}

/// Uploads the photo of a composer. A second attempt to publish uses the finished upload again.
@MainActor
final class PhotoUpload {
    private let api: OnvoAPI
    private let kind: UploadsAPI.Kind
    private var finished: (photo: UIImage, id: String)?

    /// - Parameter kind: the `photoKind` of the draft that is sent.
    init(api: OnvoAPI, kind: UploadsAPI.Kind) {
        self.api = api
        self.kind = kind
    }

    /// The file ID for the publish request.
    func id(for photo: UIImage, progress: @escaping @MainActor (Double) -> Void) async throws -> String {
        if let finished, finished.photo === photo { return finished.id }
        let file = try await MediaUploader.upload(
            image: photo, kind: kind, api: api, maxDimension: PostPhotoSize.longestSide,
            progress: { value in Task { @MainActor in progress(value) } })
        guard let id = file.fileId else { throw MediaUploader.UploadError.malformedResponse }
        try Task.checkCancellation()
        finished = (photo, id)
        return id
    }

    /// The server lost the file, so the next attempt has to send it again.
    func forget() { finished = nil }
}

/// Keeps the app running long enough to finish publishing when somebody leaves it right after
/// they tapped Post.
@MainActor
final class PublishTime {
    private var task = UIBackgroundTaskIdentifier.invalid

    init() {
        task = UIApplication.shared.beginBackgroundTask(withName: "Publish") { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
    }

    func end() {
        guard task != .invalid else { return }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
