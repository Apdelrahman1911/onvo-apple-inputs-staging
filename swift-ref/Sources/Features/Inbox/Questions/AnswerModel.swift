import Foundation
import Observation
import UIKit

/// A public answer while it is written, and its way to the server.
@MainActor @Observable
final class AnswerModel {
    enum Phase: Equatable { case editing, uploading(Double), posting }

    enum Outcome: Equatable {
        /// With the ID of the post.
        case published(String)
        /// The question was deleted, taken back or answered somewhere else.
        case gone
        case failed
        /// The game, the film or the song is no longer there. It was taken off.
        case attachmentGone
        case tooFast
        /// The account can not take another photo.
        case full(UploadLimit)
    }

    static let limit = 1000

    var text = "" { didSet { if text != oldValue { textChanged(from: oldValue) } } }
    private(set) var attachment: ComposerAttachment? { didSet { Self.unsent[key] = attachment } }
    private(set) var phase = Phase.editing

    let question: Message
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let account: String?
    @ObservationIgnored private let drafts: AnswerDrafts
    @ObservationIgnored private let photos: PhotoUpload
    @ObservationIgnored private let saver = Debouncer(delay: .milliseconds(400))
    /// The texts are on the disk. What is attached to them lives as long as the app does, because
    /// a link or a push can take the sheet away without asking.
    private static var unsent: [String: ComposerAttachment] = [:]
    @ObservationIgnored private let key: String
    /// Before the last draft was read, nothing may be written over it.
    @ObservationIgnored private var isReady = false

    init(question: Message, api: OnvoAPI, account: String?, drafts: AnswerDrafts) {
        self.question = question
        self.api = api
        self.account = account
        self.drafts = drafts
        photos = PhotoUpload(api: api, kind: MessageDraft.photoKind)
        let owner = (account ?? "") + "/"
        key = owner + question.id
        // What somebody else began on this device is not for this account.
        Self.unsent = Self.unsent.filter { $0.key.hasPrefix(owner) }
        attachment = Self.unsent[key]
    }

    /// For signing out. Answers that were not sent belong to nobody any more.
    static func forgetUnsent() { unsent = [:] }

    private var answer: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var space: PostLength.Space { PostLength.space(in: text, limit: Self.limit) }
    var isBusy: Bool { phase != .editing }

    /// A picture or a game alone is no answer.
    var canPublish: Bool { !isBusy && !answer.isEmpty && answer.fits(Self.limit) }

    var progress: Double? {
        if case .uploading(let value) = phase { return value }
        return nil
    }

    // MARK: Editing

    func start() async {
        guard !isReady else { return }
        let saved = await drafts.text(for: question.id)
        if let saved, text.isEmpty { text = saved }
        isReady = true
    }

    func attach(_ next: ComposerAttachment) {
        guard !isBusy else { return }
        withOnvoAnimation(OnvoMotion.layout) { attachment = next }
    }

    func removeAttachment() {
        guard !isBusy else { return }
        withOnvoAnimation(OnvoMotion.layout) { attachment = nil }
    }

    private func textChanged(from old: String) {
        guard isReady else { return }
        saver { [weak self] in await self?.save() }
        guard !isBusy, attachment == nil || attachment?.isGame == true, let card = PastedCard(from: old, to: text) else { return }
        let whole = text
        // A text field does not accept another text while it reports its own.
        Task { if text == whole { take(card) } }
    }

    /// A pasted game address becomes its card, but only behind an answer: the text is required.
    private func take(_ card: PastedCard) {
        guard !isBusy, !card.caption.isEmpty else { return }
        text = card.caption
        attach(.game(card.ref))
        Task {
            // The address holds an ID only. Without the name the card still works.
            guard let game = try? await api.games.card(card.ref.id), attachment == .game(card.ref) else { return }
            attachment = .game(GameRef(game, kind: card.ref.kind, room: card.ref.room))
        }
    }

    /// Writes the draft now: on closing and on the way to the background.
    func save() async {
        guard isReady else { return }
        saver.cancel()
        await drafts.save(text, for: question.id)
    }

    // MARK: Publishing

    /// Whatever goes wrong, the text and the attachment stay, and a finished upload is used again.
    func publish() async -> Outcome {
        guard canPublish else { return .failed }
        // Before anything waits, or a second tap would get this far too.
        phase = .posting
        await save()
        let time = PublishTime()
        defer {
            phase = .editing
            time.end()
        }
        let outcome = await send()
        switch outcome {
        case .published: await finish()
        case .gone: Self.unsent[key] = nil
        case .failed, .attachmentGone, .tooFast, .full: break
        }
        return outcome
    }

    private func send(isSecondUpload: Bool = false) async -> Outcome {
        guard let id = Int(question.id) else { return .gone }
        let card: PostAttachment?
        do { card = try await prepare() } catch {
            if let limit = UploadLimit(error) { return .full(limit) }
            return (error as? APIError)?.httpStatus == 429 ? .tooFast : .failed
        }
        phase = .posting

        let draft = MessageDraft(message_id: id, body: answer, attachment: card)
        let outcome = await CarefulPublish(
            send: { [api] in try await api.questions.answer(draft).postId },
            find: { [api, account, question] in
                guard let account else { return nil }
                return try await api.posts.byUser(account, limit: 5).items.first { $0.question?.id == question.id }?.postId
            }
        ).run()

        switch outcome {
        case .published(let post): return .published(post)
        case .unconfirmed: return .failed
        case .refused(let error):
            switch PublishProblem(error, attachment: card) {
            case .uploadLost where !isSecondUpload:
                photos.forget()
                return await send(isSecondUpload: true)
            case .tooFast: return .tooFast
            default: return await reason(error, hasCard: card != nil)
            }
        }
    }

    /// "Not found" is the answer for the question and for what is attached, so this asks which.
    private func reason(_ error: APIError, hasCard: Bool) async -> Outcome {
        guard error.httpStatus == 404 || (hasCard && [409, 422].contains(error.httpStatus)) else { return .failed }
        do {
            guard try await api.questions.question(id: question.id) != nil else { return .gone }
            guard hasCard else { return .failed }
            withOnvoAnimation(OnvoMotion.layout) { attachment = nil }
            return .attachmentGone
        } catch {
            return .failed
        }
    }

    private func prepare() async throws -> PostAttachment? {
        switch attachment {
        case nil: return nil
        case .game(let ref): return .game(ref.draftShare)
        case .catalog(let pick): return .catalog(pick.reference)
        case .photo(let photo):
            phase = .uploading(0)
            return .photo(uploadID: try await photos.id(for: photo) { [weak self] value in
                if case .uploading(let last) = self?.phase, value > last { self?.phase = .uploading(value) }
            })
        }
    }

    private func finish() async {
        isReady = false
        saver.cancel()
        Self.unsent[key] = nil
        await drafts.save("", for: question.id)
    }
}
