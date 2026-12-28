import Observation
import SwiftUI
import UIKit

/// A new post while it is written: its text, its audience, one attachment, the draft on this
/// device and the way to the server.
@MainActor @Observable
final class ComposeModel {
    enum Phase: Equatable {
        case editing
        /// Can still be stopped.
        case uploading(Double)
        /// The request is on its way. Nobody can take it back.
        case posting
    }

    private(set) var phase = Phase.editing
    var text = "" { didSet { textChanged(from: oldValue) } }
    var audience = PostVisibility.public { didSet { if audience != oldValue { changed() } } }
    var topic: Category? { didSet { if topic != oldValue { changed() } } }
    private(set) var attachment: ComposerAttachment?
    /// The text on screen comes from the last visit.
    private(set) var isRestored = false
    /// After too many attempts the button rests, because each further one counts too.
    private(set) var isPaused = false
    /// The account can not take another photo. The page explains it and offers the plans.
    var uploadLimit: UploadLimit?

    @ObservationIgnored private let api: OnvoAPI
    /// Nil when the app started without a connection.
    @ObservationIgnored private let account: String?
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let drafts: PostDrafts
    @ObservationIgnored private let photos: PhotoUpload
    @ObservationIgnored private let saver = Debouncer(delay: .milliseconds(500))
    @ObservationIgnored private var hasStarted = false
    /// The last draft has been read. Before that nothing may be written over it.
    @ObservationIgnored private var isReady = false
    /// What the composer was opened with, when there was no draft.
    @ObservationIgnored private var given: SavedPost?
    /// The draft as it came back. Without a change there is nothing to ask about.
    @ObservationIgnored private var kept: SavedPost?
    @ObservationIgnored private var givenCard: ComposerAttachment?
    /// The post is out or thrown away. Nothing may write the draft again.
    @ObservationIgnored private var isOver = false
    @ObservationIgnored private var photoIsNew = false
    @ObservationIgnored private var turnOfPhoto = 0
    @ObservationIgnored private var roomIsOld = false
    /// Addresses without a game. They stay text.
    @ObservationIgnored private var deadAddresses: Set<String> = []
    @ObservationIgnored private var upload: Task<String, any Error>?

    init(api: OnvoAPI, account: String?, toasts: ToastCenter, drafts: PostDrafts = .shared) {
        self.api = api
        self.account = account
        self.toasts = toasts
        self.drafts = drafts
        photos = PhotoUpload(api: api, kind: PostDraft.photoKind)
    }

    // MARK: What the view asks

    var isBusy: Bool { phase != .editing }
    var isPosting: Bool { phase == .posting }
    var hasContent: Bool { attachment != nil || !text.allSatisfy(\.isWhitespace) }
    var space: PostLength.Space { PostLength.space(in: text, limit: PostLength.postLimit) }

    /// Leaving would lose something the person made. A card that came along with the sheet and
    /// was never touched is not worth a question.
    var asksBeforeLeaving: Bool { hasContent && snapshot != given && snapshot != kept }

    var canPost: Bool {
        if case .over = space { return false }
        return hasContent && !isBusy && !isPaused
    }

    // MARK: Start

    /// Brings back the last draft and puts what the composer was opened with on top of it.
    func start(with draft: ComposeDraft) async {
        guard !hasStarted else { return }
        hasStarted = true
        let given = draft.game.map { game in
            ComposerAttachment.game(GameRef(game, kind: draft.room == nil ? draft.kind : .room, room: draft.room?.id))
        }
        attachment = given
        givenCard = given
        let saved = await drafts.load(for: account)
        // Decoded before it is shown, because drawing it would do that on the main thread.
        let photo = saved?.photo.flatMap(UIImage.init(data:))
        let ready = await photo?.byPreparingForDisplay() ?? photo
        // The person may have typed already.
        let typed = text
        if let saved {
            text = [saved.post.text, draft.text, typed].filter { !$0.isEmpty }.joined(separator: "\n")
            audience = saved.post.audience
            topic = saved.post.topic
            if attachment == nil { attachment = Self.attachment(of: saved.post, photo: ready) }
            if given == nil, case .game(let card) = attachment { roomIsOld = card.kind == .room }
            isRestored = true
            if given == nil, draft.text.isEmpty, typed.isEmpty { kept = snapshot }
        } else {
            text = draft.text
            self.given = snapshot
            text += typed
        }
        isReady = true
        if isRestored ? given != nil : !typed.isEmpty { changed() }
    }

    private static func attachment(of post: SavedPost, photo: UIImage?) -> ComposerAttachment? {
        switch post.card {
        case .photo: photo.map(ComposerAttachment.photo)
        case .game(let game): .game(game.ref)
        case .catalog(let pick): .catalog(pick)
        case nil: nil
        }
    }

    // MARK: Editing

    func attach(_ next: ComposerAttachment) {
        guard !isBusy else { return }
        withOnvoAnimation(OnvoMotion.layout) { attachment = next }
        if case .photo = next {
            photoIsNew = true
            turnOfPhoto = DraftTurn.next()
        }
        roomIsOld = false
        changed()
    }

    func removeAttachment() {
        guard !isBusy else { return }
        withOnvoAnimation(OnvoMotion.layout) { attachment = nil }
        changed()
    }

    private func textChanged(from old: String) {
        guard text != old else { return }
        changed()
        guard isReady, !isBusy, let card = PastedCard(from: old, to: text) else { return }
        let whole = text
        // A text field does not accept another text while it reports its own.
        Task { if text == whole { take(card) } }
    }

    /// Turns a pasted game address into its card. A photo or a film stays, because a post
    /// carries one thing only.
    private func take(_ card: PastedCard) {
        guard !isBusy, !deadAddresses.contains(card.address), attachment == nil || attachment?.isGame == true else { return }
        text = card.caption
        attach(.game(card.ref))
        Task { await fill(card) }
    }

    /// The address holds an ID only. The name and the art come from the store.
    private func fill(_ card: PastedCard) async {
        do {
            let game = try await api.games.card(card.ref.id)
            guard attachment == .game(card.ref) else { return }
            attachment = .game(GameRef(game, kind: card.ref.kind, room: card.ref.room))
            changed()
        } catch let error as APIError where error.httpStatus == 404 {
            deadAddresses.insert(card.address)
            guard attachment == .game(card.ref), !isBusy else { return }
            removeAttachment()
            text = text.isEmpty ? card.address : text + " " + card.address
        } catch {
            // The card can still be posted. The server fills in the rest.
        }
    }

    // MARK: Draft

    private func changed() {
        guard isReady, !isOver else { return }
        saver { [weak self] in await self?.save() }
    }

    /// Writes the draft now: before publishing, on the way to the background and on closing.
    func save() async {
        guard isReady, !isOver else { return }
        saver.cancel()
        let turn = DraftTurn.next()
        let post = snapshot
        var file: Data?
        if photoIsNew, case .photo(let photo) = attachment {
            file = await Task.detached { photo.jpegData(compressionQuality: 0.9) }.value
        }
        guard !isOver else { return }
        await drafts.save(post, photo: file, for: account, turn: turn)
        // Not earlier: a save that overtakes this one has to bring the picture itself.
        if file != nil, turnOfPhoto < turn { photoIsNew = false }
    }

    /// The sheet goes, however that came about. An untouched card is no draft, and a text that was
    /// emptied must not come back.
    func close() async {
        guard isReady, !isOver else { return }
        guard hasContent, snapshot == given else { return await save() }
        saver.cancel()
        await drafts.remove(turn: DraftTurn.next())
    }

    private var snapshot: SavedPost {
        let card: SavedPost.Card? = switch attachment {
        case .photo: .photo
        case .game(let ref): .game(SavedGame(ref))
        case .catalog(let pick): .catalog(pick)
        case nil: nil
        }
        return SavedPost(text: text, audience: audience, topic: topic, card: card)
    }

    /// Throws the text away for good.
    func discard() {
        isOver = true
        saver.cancel()
        let turn = DraftTurn.next()
        Task { [drafts] in await drafts.remove(turn: turn) }
    }

    /// Leaves only what the composer was opened with, for somebody who did not come for the old draft.
    func startOver() {
        guard !isBusy else { return }
        text = ""
        audience = .public
        topic = nil
        withOnvoAnimation(OnvoMotion.layout) {
            attachment = givenCard
            isRestored = false
        }
        // What is left came along with the sheet, as if there had been no draft.
        given = snapshot
        changed()
    }

    // MARK: Publishing

    func stopUpload() { upload?.cancel() }

    /// Publishes the post and gives its ID. Nil when it did not work: then everything is still
    /// here and the person has been told why.
    func publish() async -> String? {
        guard canPost else { return nil }
        guard NetworkStatus.shared.isOnline else {
            toasts.error(tr("toast.networkError"))
            return nil
        }
        phase = .posting
        if attachment == nil || attachment?.isGame == true, let card = PastedCard(in: text), !deadAddresses.contains(card.address) {
            text = card.caption
            attachment = .game(card.ref)
        }
        let time = PublishTime()
        defer { time.end() }
        await save()
        guard let post = await send() else {
            phase = .editing
            return nil
        }
        discard()
        return post
    }

    private func send(isSecondUpload: Bool = false) async -> String? {
        if roomIsOld, await roomIsClosed() {
            dropRoom()
            return nil
        }
        let card: PostAttachment?
        do {
            card = try await prepare()
        } catch {
            uploadFailed(error)
            return nil
        }
        phase = .posting

        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let draft = PostDraft(body: body.isEmpty ? nil : body, attachment: card,
                              // Without a choice the server guesses from the text, which says little about a game.
                              category: (topic ?? (attachment?.isGame == true ? .gaming : nil))?.rawValue,
                              visibility: audience)
        let sent = SentPost(author: account ?? "", text: body, attachment: card, sentAt: Date())
        let outcome = await CarefulPublish(
            send: { [api] in try await api.posts.create(draft).postId },
            find: { [api, account] in
                guard let account else { return nil }
                return sent.find(in: try await api.posts.byUser(account, limit: 5).items)
            }
        ).run()

        switch outcome {
        case .published(let post): return post
        case .unconfirmed: toasts.error(tr("feed.composer.unconfirmed"))
        case .refused(let error):
            let problem = PublishProblem(error, attachment: card)
            if problem == .uploadLost, !isSecondUpload {
                photos.forget()
                return await send(isSecondUpload: true)
            }
            refused(problem, error)
        }
        return nil
    }

    private func prepare() async throws -> PostAttachment? {
        switch attachment {
        case nil: return nil
        case .game(let ref): return .game(ref.draftShare)
        case .catalog(let pick): return .catalog(pick.reference)
        case .photo(let photo):
            phase = .uploading(0)
            let work = Task { [photos] in
                try await photos.id(for: photo) { [weak self] value in
                    if case .uploading(let last) = self?.phase, value > last { self?.phase = .uploading(value) }
                }
            }
            upload = work
            defer { upload = nil }
            return .photo(uploadID: try await work.value)
        }
    }

    /// Only a room of the last visit is asked for. False when nobody answers: then the server
    /// decides when it gets the post.
    private func roomIsClosed() async -> Bool {
        guard case .game(let card) = attachment, card.kind == .room, let id = card.room,
              let rooms = try? await api.rooms.list(card.id) else { return false }
        return rooms.first { $0.id == id }?.hasOpenSeat != true
    }

    private func dropRoom() {
        withOnvoAnimation(OnvoMotion.layout) { attachment = nil }
        roomIsOld = false
        toasts.info(tr("invite.card.roomEnded"))
        changedAfterRefusal()
    }

    private func uploadFailed(_ error: any Error) {
        if error is CancellationError { return }
        if let limit = UploadLimit(error) { return uploadLimit = limit }
        switch PublishProblem(upload: error) {
        case .storageFull: toasts.error(tr("feed.composer.uploadQuota"))
        case .tooFast: rest(after: error)
        default: toasts.error(tr("feed.composer.uploadFailed"))
        }
    }

    private func refused(_ problem: PublishProblem, _ error: APIError) {
        switch problem {
        case .roomGone: dropRoom()
        case .attachmentGone:
            withOnvoAnimation(OnvoMotion.layout) { attachment = nil }
            toasts.error(tr("notif.unavailable"))
            changedAfterRefusal()
        case .uploadLost:
            photos.forget()
            toasts.error(tr("feed.composer.uploadFailed"))
        case .tooFast: rest(after: error)
        case .storageFull, .other: toasts.error(tr("feed.composer.failed"))
        }
    }

    private func changedAfterRefusal() { Task { await save() } }

    private func rest(after error: any Error) {
        toasts.failure(error)
        isPaused = true
        Task {
            try? await Task.sleep(for: .seconds(10))
            isPaused = false
        }
    }
}
