import Observation
import SwiftUI
import UIKit

/// Writes a post about another post.
struct QuoteSheet: View {
    let message: Message
    @Environment(AppModel.self) private var app
    @State private var model: QuoteModel?

    var body: some View {
        Group {
            if let model { QuotePage(model: model) } else { Color.clear }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .onAppear {
            if model == nil { model = QuoteModel(message, api: app.api, account: app.status?.user.id, toasts: app.toasts) }
        }
    }
}

private struct QuotePage: View {
    @Bindable var model: QuoteModel
    @Environment(AppModel.self) private var app
    @Environment(\.postChanges) private var changes
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isWriting: Bool
    @State private var showsLibrary = false
    @State private var showsCamera = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                ComposerField(text: $model.text, prompt: tr("postMenu.quotePlaceholder")).focused($isWriting)
                if let photo = model.photo {
                    AttachmentPreview(attachment: .photo(photo), progress: model.progress) { model.setPhoto(nil) }
                }
                // Without the ID of its post the card is only a picture of it, not a link.
                QuotedPost(quote: .init(id: model.message.id, postId: nil, body: model.preview,
                                        isAnonymous: model.message.isAnonymous, author: model.message.author))
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.md)
            .disabled(model.isBusy)
        }
        .scrollDismissesKeyboard(.interactively)
        .readableWidth()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ComposerTools(tools: model.photo == nil ? [.photo] : [], space: model.space,
                          onPick: { _ in showsLibrary = true }, onCamera: { showsCamera = true })
                .disabled(model.isBusy)
        }
        .picksPostPhoto(library: $showsLibrary, camera: $showsCamera) { model.setPhoto($0) }
        .uploadLimitAlert($model.uploadLimit)
        .composerBar(tr("postMenu.quote"), action: tr(model.isBusy ? "compose.posting" : "postMenu.quote"),
                     isReady: model.canPost, isBusy: model.isBusy, canCancel: !model.isPosting, onCancel: cancel, onAction: post)
        // Closing keeps the text for the next time, so there is nothing to ask.
        .interactiveDismissDisabled(model.isBusy)
        .onAppear { isWriting = true }
    }

    private func cancel() {
        if model.isBusy { model.stopUpload() } else { dismiss() }
    }

    private func post() {
        isWriting = false
        Task { [app, changes, dismiss] in
            switch await model.publish() {
            case .kept: break
            case .gone:
                changes?.postGone(model.message)
                dismiss()
            case .published(let post):
                Haptics.play(.success)
                dismiss()
                guard let post else { return app.toasts.success(tr("postMenu.quoted")) }
                changes?.announce(post, api: app.api)
                app.toasts.success(tr("postMenu.quoted"), action: .init(title: tr("feed.composer.view")) {
                    app.router.open(.thread(postId: post))
                })
            }
        }
    }
}

@MainActor @Observable
final class QuoteModel {
    enum Result {
        /// The server did not always say which post it became.
        case published(String?)
        /// The quoted post no longer exists.
        case gone
        /// Nothing happened and the text is still here.
        case kept
    }

    let message: Message
    var text: String { didSet { keep() } }
    private(set) var photo: UIImage?
    private(set) var phase = ComposeModel.Phase.editing
    private(set) var isPaused = false
    /// The account can not take another photo. The page explains it and offers the plans.
    var uploadLimit: UploadLimit?

    /// Unsent quotes live as long as the app does.
    private static var unsent: [String: (text: String, photo: UIImage?)] = [:]

    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let account: String?
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let photos: PhotoUpload
    @ObservationIgnored private var upload: Task<String, any Error>?
    private var key: String { (account ?? "") + "/" + message.id }

    init(_ message: Message, api: OnvoAPI, account: String?, toasts: ToastCenter) {
        self.message = message
        self.api = api
        self.account = account
        self.toasts = toasts
        photos = PhotoUpload(api: api, kind: MessageDraft.photoKind)
        // What somebody else began on this device is not for this account.
        Self.unsent = Self.unsent.filter { $0.key.hasPrefix((account ?? "") + "/") }
        let draft = Self.unsent[(account ?? "") + "/" + message.id]
        text = draft?.text ?? ""
        photo = draft?.photo
    }

    /// For signing out. Quotes that were not sent belong to nobody any more.
    static func forgetUnsent() { unsent = [:] }

    var isBusy: Bool { phase != .editing }
    var isPosting: Bool { phase == .posting }
    var space: PostLength.Space { PostLength.space(in: text, limit: PostLength.postLimit) }
    var progress: Double? {
        if case .uploading(let value) = phase { return value }
        return nil
    }

    /// A photo alone would be dropped by the server, so a quote needs words.
    var canPost: Bool {
        if case .over = space { return false }
        return !text.allSatisfy(\.isWhitespace) && !isBusy && !isPaused
    }

    /// What the original says, or what it shows when it says nothing.
    var preview: String? {
        if let body = message.body, !body.allSatisfy(\.isWhitespace) { return body }
        return message.game?.title ?? message.attachment?.title ?? (message.mediaUrl == nil ? nil : tr("media.photo"))
    }

    func setPhoto(_ photo: UIImage?) {
        guard !isBusy else { return }
        withOnvoAnimation(OnvoMotion.layout) { self.photo = photo }
        keep()
    }

    private func keep() { Self.unsent[key] = text.isEmpty && photo == nil ? nil : (text, photo) }

    func stopUpload() { upload?.cancel() }

    func publish() async -> Result {
        guard canPost else { return .kept }
        guard NetworkStatus.shared.isOnline else {
            toasts.error(tr("toast.networkError"))
            return .kept
        }
        let time = PublishTime()
        defer {
            time.end()
            phase = .editing
        }
        phase = .posting
        return await send()
    }

    private func send(isSecondUpload: Bool = false) async -> Result {
        var file: String?
        if let photo {
            phase = .uploading(0)
            let work = Task { [photos] in
                try await photos.id(for: photo) { [weak self] value in
                    if case .uploading(let last) = self?.phase, value > last { self?.phase = .uploading(value) }
                }
            }
            upload = work
            defer { upload = nil }
            do {
                file = try await work.value
            } catch {
                failed(uploading: error)
                return .kept
            }
            phase = .posting
        }

        let body = text.trimmingCharacters(in: .whitespacesAndNewlines), id = message.id
        let card = file.map(PostAttachment.photo), picture = file
        let sent = SentPost(author: account ?? "", text: body, attachment: card, quoting: id, sentAt: Date())
        let outcome = await CarefulPublish(
            send: { [api] in try await api.engage.quote(messageId: id, body: body, photo: picture).postId ?? "" },
            find: { [api, account] in
                guard let account else { return nil }
                return sent.find(in: try await api.posts.byUser(account, limit: 5).items)
            }
        ).run()
        switch outcome {
        case .published(let post):
            Self.unsent[key] = nil
            return .published(post.isEmpty ? nil : post)
        case .unconfirmed:
            toasts.error(tr("feed.composer.unconfirmed"))
        case .refused(let error) where error.httpStatus == 404:
            Self.unsent[key] = nil
            toasts.error(tr("notif.unavailable"))
            return .gone
        case .refused(let error):
            switch PublishProblem(error, attachment: card) {
            case .uploadLost where !isSecondUpload:
                photos.forget()
                return await send(isSecondUpload: true)
            case .tooFast: rest(after: error)
            default: toasts.error(tr("settings.account.actionError"))
            }
        }
        return .kept
    }

    private func failed(uploading error: any Error) {
        if error is CancellationError { return }
        if let limit = UploadLimit(error) { return uploadLimit = limit }
        switch PublishProblem(upload: error) {
        case .storageFull: toasts.error(tr("feed.composer.uploadQuota"))
        case .tooFast: rest(after: error)
        default: toasts.error(tr("feed.composer.uploadFailed"))
        }
    }

    private func rest(after error: any Error) {
        toasts.failure(error)
        isPaused = true
        Task {
            try? await Task.sleep(for: .seconds(10))
            isPaused = false
        }
    }
}
