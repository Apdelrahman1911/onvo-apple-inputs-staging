import Observation
import SwiftUI

/// The own pictures behind chats. They stay on this phone, so nobody else ever sees them.
@MainActor @Observable
final class ChatWallpapers {
    static let shared = ChatWallpapers()

    /// Nil inside stands for a chat without a picture.
    private var pictures: [String: UIImage?] = [:]
    @ObservationIgnored private let folder: URL

    /// As large as the largest screen needs it.
    private static let longSide: CGFloat = 2_000

    init(folder: URL = .applicationSupportDirectory.appendingPathComponent("ChatWallpapers", isDirectory: true)) {
        self.folder = folder
    }

    func picture(behind chat: ChatID, of viewer: String?) -> UIImage? {
        let name = Self.name(chat, viewer)
        return pictures[name] ?? nil
    }

    /// Reads it from the phone, once.
    func load(_ chat: ChatID, of viewer: String?) async {
        let name = Self.name(chat, viewer)
        guard pictures[name] == nil else { return }
        let file = folder.appendingPathComponent(name)
        let picture = await Task.detached { UIImage(contentsOfFile: file.path)?.preparingForDisplay() }.value
        if pictures[name] == nil { pictures[name] = .some(picture) }
    }

    /// Nil takes the picture away.
    func set(_ picture: UIImage?, behind chat: ChatID, of viewer: String?) {
        let name = Self.name(chat, viewer), folder = folder
        pictures[name] = .some(picture)
        Task.detached {
            let file = folder.appendingPathComponent(name)
            guard let data = picture?.jpegData(compressionQuality: 0.86) else {
                try? FileManager.default.removeItem(at: file)
                return
            }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: file, options: [.atomic, .completeFileProtection])
        }
    }

    func erase() {
        pictures = [:]
        try? FileManager.default.removeItem(at: folder)
    }

    /// A photo of the phone in the size a screen needs.
    nonisolated static func fitted(_ data: Data) async -> UIImage? {
        guard let photo = UIImage(data: data) else { return nil }
        let scale = min(1, longSide / max(photo.size.width * photo.scale, photo.size.height * photo.scale, 1))
        let size = CGSize(width: photo.size.width * photo.scale * scale, height: photo.size.height * photo.scale * scale)
        return await photo.byPreparingThumbnail(ofSize: size)
    }

    private static func name(_ chat: ChatID, _ viewer: String?) -> String {
        let chat = switch chat {
        case .direct(let id): "direct-" + id
        case .group(let id): "group-" + id
        }
        return [viewer ?? "", chat].joined(separator: "-").filter { $0.isLetter || $0.isNumber || $0 == "-" } + ".jpg"
    }
}
