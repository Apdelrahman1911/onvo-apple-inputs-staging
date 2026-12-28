import Foundation

/// One picture of a listing while it is edited.
struct Artwork: Codable, Sendable, Hashable, Identifiable {
    enum Source: Codable, Sendable, Hashable {
        /// Part of the saved listing, by its address.
        case saved(String)
        /// Chosen on this phone. The name of a file in `EditStore`.
        case picked(String)
    }

    var id = UUID()
    var source: Source
    /// The upload that is finished. A second attempt to save does not send the picture again.
    var fileID: String?

    var address: String? {
        if case .saved(let address) = source { return address }
        return nil
    }
}

extension [Artwork] {
    init(saved addresses: [String]) { self = addresses.map { Artwork(source: .saved($0)) } }

    /// The same pictures in the same order. IDs are only for the screen.
    func isSame(as addresses: [String]) -> Bool { map(\.address) == addresses.map(Optional.some) }

    /// The order for the server. Saved pictures go by their place in the listing it has now.
    /// Nil while a picture is not uploaded, or when the listing no longer has it.
    func gallery(in saved: [String]) -> [GameImage]? {
        var free = Set(saved.indices)
        var gallery: [GameImage] = []
        for art in self {
            switch art.source {
            case .saved(let address):
                // Two equal pictures are possible, and every place can be named once.
                guard let index = saved.indices.first(where: { free.contains($0) && saved[$0] == address }) else { return nil }
                free.remove(index)
                gallery.append(.existing(index))
            case .picked:
                guard let file = art.fileID else { return nil }
                gallery.append(.uploaded(fileID: file))
            }
        }
        return gallery
    }

    /// These edits on top of newer pictures. An order that was not touched takes theirs.
    /// Otherwise pictures that are gone there go here too, and new ones of theirs join at the end.
    func moved(from old: [String], to new: [String]) -> [Artwork] {
        if isSame(as: old) { return [Artwork](saved: new) }
        let kept = filter { art in art.address.map(new.contains) ?? true }
        let theirs = new.filter { !old.contains($0) }.map { Artwork(source: .saved($0)) }
        return Array((kept + theirs).prefix(Swift.max(GameLimits.maxGallery, new.count)))
    }
}
