import Foundation

/// The own profile while it is edited. Only what differs from the loaded one is ever sent.
struct ProfileDraft: Equatable {
    enum Photo: Equatable {
        case kept, removed
        case uploaded(id: String)
    }

    struct Link: Identifiable, Equatable {
        let id: String
        /// Raw, because a kind this build does not know has to survive saving.
        let type: String
        var url: String
        var title: String?

        var kind: LinkType? { LinkType(rawValue: type) }

        /// Nothing typed after the address of the network.
        var isEmpty: Bool {
            let text = url.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty || text == kind?.prefix
        }

        var destination: URL? {
            kind.flatMap { ProfileLink(id: id, type: $0, url: url, title: title).destination }
        }

        var isInvalid: Bool { kind != nil && !isEmpty && destination == nil }

        fileprivate var input: ProfileLinkInput {
            let text = url.trimmingCharacters(in: .whitespacesAndNewlines)
            // The web opens what is stored, so an address needs its beginning.
            let isWhole = kind == nil || text.contains("://") || text.lowercased().hasPrefix("mailto:")
            return ProfileLinkInput(type: type, url: isWhole ? text : destination?.absoluteString ?? text, title: title)
        }
    }

    enum Limit {
        static let displayName = 60, givenName = 30, bio = 280
    }

    var displayName: String { didSet { displayName = Self.cut(displayName, Limit.displayName) } }
    var givenName: String { didSet { givenName = Self.cut(givenName, Limit.givenName) } }
    var bio: String { didSet { bio = Self.cut(bio, Limit.bio) } }
    var interests: [String]
    var skin: ProfileSkin
    var header: ProfileHeader
    /// The file of a cover that was uploaded here.
    var headerUpload: String?
    var photo = Photo.kept
    var smallAvatar: Bool
    var showCountry: Bool
    var showGender: Bool
    var showRoom: Bool
    var links: [Link]

    init(_ info: SettingsInfo) {
        let user = info.user
        displayName = user.displayName ?? ""
        givenName = user.givenName ?? ""
        bio = user.bio ?? ""
        interests = user.preferredCategories ?? []
        skin = user.skin
        header = user.header
        smallAvatar = user.smallAvatar
        showCountry = user.showCountry
        showGender = user.showGender
        showRoom = user.showRoom
        links = info.links.sorted { $0.position < $1.position }
            .map { Link(id: $0.id, type: $0.type, url: $0.url, title: $0.title) }
    }

    // MARK: Interests

    var canAddInterest: Bool { interests.count < ProfileUpdate.maxInterests }

    mutating func toggleInterest(_ topic: String) {
        if interests.contains(topic) { interests.removeAll { $0 == topic } } else if canAddInterest { interests.append(topic) }
    }

    /// Everything on offer, and whatever else was chosen elsewhere.
    static func topics(chosen: [String]) -> [String] {
        let offered = Category.allCases.map(\.rawValue)
        return offered + chosen.filter { !offered.contains($0) }
    }

    // MARK: Links

    /// One link for each network.
    var unusedLinks: [LinkType] {
        guard links.count < ProfileLink.maxCount else { return [] }
        let used = Set(links.map(\.type))
        return LinkType.allCases.filter { !used.contains($0.rawValue) }
    }

    mutating func addLink(_ type: LinkType) {
        links.append(Link(id: UUID().uuidString, type: type.rawValue, url: type.prefix, title: nil))
    }

    var hasInvalidLinks: Bool { links.contains(where: \.isInvalid) }

    /// The whole list, because the server replaces it. A link nobody filled in is left out.
    var linkInputs: [ProfileLinkInput] { links.filter { $0.kind == nil || !$0.isEmpty }.map(\.input) }

    // MARK: Changes

    func update(from old: ProfileDraft) -> ProfileUpdate {
        func text(_ path: KeyPath<ProfileDraft, String>) -> String? {
            let new = self[keyPath: path].trimmingCharacters(in: .whitespacesAndNewlines)
            return new == old[keyPath: path].trimmingCharacters(in: .whitespacesAndNewlines) ? nil : new
        }
        func value<Value: Equatable>(_ path: KeyPath<ProfileDraft, Value>) -> Value? {
            self[keyPath: path] == old[keyPath: path] ? nil : self[keyPath: path]
        }
        var update = ProfileUpdate()
        update.displayName = text(\.displayName)
        update.givenName = text(\.givenName)
        update.bio = text(\.bio)
        if photo != old.photo {
            switch photo {
            case .kept: break
            case .removed: update.clearAvatar = true
            case .uploaded(let id): update.avatarUploadId = id
            }
        }
        if Set(interests) != Set(old.interests) { update.preferredCategories = interests }
        update.skin = value(\.skin)
        update.header = value(\.header)
        if headerUpload != old.headerUpload { update.headerUploadId = headerUpload }
        update.smallAvatar = value(\.smallAvatar)
        update.showCountry = value(\.showCountry)
        update.showGender = value(\.showGender)
        update.showRoom = value(\.showRoom)
        return update
    }

    func changesLinks(from old: ProfileDraft) -> Bool { linkInputs != old.linkInputs }

    func differs(from old: ProfileDraft) -> Bool { !update(from: old).isEmpty || changesLinks(from: old) || hasInvalidLinks }

    /// The server cuts longer texts without a word, so they are never typed. It counts like JavaScript.
    private static func cut(_ text: String, _ limit: Int) -> String {
        guard text.utf16.count > limit else { return text }
        var length = 0
        return String(text.prefix { character in
            length += character.utf16.count
            return length <= limit
        })
    }
}
