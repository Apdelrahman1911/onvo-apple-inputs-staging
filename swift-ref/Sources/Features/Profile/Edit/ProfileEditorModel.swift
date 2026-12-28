import Observation
import UIKit

/// Loads, uploads and saves the own profile.
@MainActor @Observable
final class ProfileEditorModel {
    enum Upload: Hashable { case avatar, cover }
    enum Failure: Equatable {
        case save
        case upload(Upload)
    }

    var draft: ProfileDraft? {
        didSet { if draft != oldValue, failure == .save { failure = nil } }
    }
    private(set) var original: ProfileDraft?
    private(set) var user: SettingsInfo.User?
    private(set) var looks: [ProfileLook] = []
    private(set) var loadError: APIError?
    private(set) var games = LoadState<[Game]>.idle
    private(set) var isSaving = false
    private(set) var uploads: Set<Upload> = []
    private(set) var failure: Failure?
    /// The account can not take another photo. The page explains it and offers the plans.
    var uploadLimit: UploadLimit?
    /// The profile is saved and only the links are not.
    private(set) var isPartlySaved = false
    /// What was cropped here, shown before the server has it.
    private(set) var avatar: UIImage?
    private(set) var cover: UIImage?

    @ObservationIgnored private let api: OnvoAPI

    init(api: OnvoAPI) { self.api = api }

    var hasChanges: Bool {
        guard let draft, let original else { return false }
        return draft.differs(from: original)
    }

    var canSave: Bool { hasChanges && !isSaving && uploads.isEmpty && draft?.hasInvalidLinks == false }

    // MARK: Loading

    /// Nothing can be saved before this: links and titles that are not known yet would be lost.
    func load(_ settings: SettingsStore) async {
        guard draft == nil else { return }
        loadError = nil
        await settings.load()
        guard draft == nil else { return }
        guard let info = settings.info.value else { return loadError = settings.info.error }
        user = info.user
        looks = info.looks
        let loaded = ProfileDraft(info)
        original = loaded
        draft = loaded
        await loadGames()
    }

    func loadGames() async {
        guard let name = user?.username else { return }
        games.begin()
        do {
            let page = try await api.games.list(GameQuery(creator: name))
            games.finish(.success(page.items.filter { $0.creator.caseInsensitiveCompare(name) == .orderedSame }))
        } catch {
            games.finish(.failure(error))
        }
    }

    // MARK: Photos

    /// Both upload as soon as they are cropped, so that saving is quick. A failure keeps the old one.
    func use(_ image: UIImage, as target: Upload) async {
        guard uploads.insert(target).inserted else { return }
        failure = nil
        let old = target == .avatar ? avatar : cover
        if target == .avatar { avatar = image } else { cover = image }
        defer { uploads.remove(target) }
        do {
            let file = try await MediaUploader.upload(image: image, kind: target == .avatar ? .avatar : .header, api: api,
                                                      quality: target == .avatar ? 0.96 : 0.91)
            guard let id = file.fileId else { throw CancellationError() }
            if target == .avatar {
                draft?.photo = .uploaded(id: id)
            } else {
                draft?.headerUpload = id
                draft?.header = .image
            }
        } catch {
            if target == .avatar { avatar = old } else { cover = old }
            uploadLimit = UploadLimit(error)
            if uploadLimit == nil { failure = .upload(target) }
        }
    }

    var hasPhoto: Bool {
        switch draft?.photo {
        case .uploaded: true
        case .kept: user?.avatarUrl != nil
        case .removed, nil: false
        }
    }

    func removePhoto() {
        avatar = nil
        // Without a stored photo there is nothing to take away on the server.
        draft?.photo = user?.avatarUrl == nil ? .kept : .removed
    }

    /// The server refuses a photo cover before there is a photo.
    var hasCoverPhoto: Bool { draft?.headerUpload != nil || user?.headerUrl != nil }

    // MARK: Saving

    /// The profile, then the links. When only the links fail, a second try sends only them.
    func save() async -> Bool {
        guard canSave, let draft, let original else { return false }
        isSaving = true
        failure = nil
        defer { isSaving = false }
        do {
            let update = draft.update(from: original)
            if !update.isEmpty { try await api.settings.update(update) }
            var saved = draft
            saved.links = original.links
            self.original = saved
            isPartlySaved = !update.isEmpty
            if draft.changesLinks(from: original) { try await api.settings.setLinks(draft.linkInputs) }
            self.original = draft
            isPartlySaved = false
            return true
        } catch {
            failure = .save
            Haptics.play(.failure)
            return false
        }
    }
}
