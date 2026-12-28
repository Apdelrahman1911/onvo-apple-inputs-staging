import Foundation

/// What an avatar shows: a photo, or a letter.
enum AvatarFace: Equatable {
    case picture(URL, fallback: URL?)
    case initial(String)
    /// Nothing is known about the person, not even a name.
    case person

    init(address: String?, fallback: String? = nil, name: String) {
        let addresses = [address, fallback].compactMap { $0 }
        if let first = addresses.first(where: { !Self.isStandIn($0) }), let url = MediaURL.resolve(first) {
            let second = fallback.flatMap { Self.isStandIn($0) ? nil : MediaURL.resolve($0) }
            self = .picture(url, fallback: second == url ? nil : second)
        } else {
            self = Self.placeholder(for: name)
        }
    }

    var isPicture: Bool { if case .picture = self { true } else { false } }

    /// Somebody without a name. The picture is the server's, whatever it is.
    static func guest(_ address: String?) -> AvatarFace {
        MediaURL.resolve(address).map { .picture($0, fallback: nil) } ?? .person
    }

    static func placeholder(for name: String) -> AvatarFace {
        CoverTone.initial(of: name).map(AvatarFace.initial) ?? .person
    }

    /// The API sends the address of a gray figure for accounts without a photo. A letter
    /// tells people apart, so that figure is not shown. The web client does the same.
    private static func isStandIn(_ address: String) -> Bool {
        address.isEmpty
            || address.range(of: #"/avatar/0{32}(\?|$)|/profile/user\.jpg$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
