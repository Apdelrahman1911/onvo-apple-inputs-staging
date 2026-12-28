import Foundation

/// A picture that can be opened in the viewer: a screenshot, a post's photo, an avatar.
struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String
    let address: String
    /// What VoiceOver says instead of "Photo", such as "Screenshot 2" or a person's name.
    let label: String?

    init(_ address: String, id: String? = nil, label: String? = nil) {
        self.id = id ?? address
        self.address = address
        self.label = label
    }

    /// One item per address. An address that comes twice still gives two pages.
    static func list(_ addresses: [String], label: (Int) -> String? = { _ in nil }) -> [MediaItem] {
        var seen: [String: Int] = [:]
        return addresses.enumerated().map { index, address in
            let repeats = seen[address, default: 0]
            seen[address] = repeats + 1
            return MediaItem(address, id: repeats == 0 ? address : "\(address)#\(repeats)", label: label(index))
        }
    }
}

/// Opens the viewer at one of several pictures.
struct MediaViewerRequest: Identifiable {
    let id = UUID()
    let items: [MediaItem]
    let start: MediaItem.ID

    init?(_ items: [MediaItem], start: MediaItem.ID? = nil) {
        guard let first = items.first else { return nil }
        self.items = items
        self.start = items.first { $0.id == start }?.id ?? first.id
    }
}
