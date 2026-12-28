import SwiftUI

/// Answers a question in public: the question above, the own face and words below it, joined by
/// a line like the post they are going to be.
///
///     .sheet(item: $answering) { AnswerSheet(question: $0) }
struct AnswerSheet: View {
    let question: Message
    @Environment(AppModel.self) private var model
    @State private var answer: AnswerModel?

    var body: some View {
        Group {
            if let answer { AnswerPage(answer: answer) } else { Color.clear }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard answer == nil else { return }
            answer = AnswerModel(question: question, api: model.api, account: model.status?.user.id, drafts: model.inbox.drafts)
        }
    }
}

private struct AnswerPage: View {
    @Bindable var answer: AnswerModel
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scene
    @Environment(\.postChanges) private var posts
    @FocusState private var isWriting: Bool
    @State private var picker: Picker?
    @State private var picksPhoto = false
    @State private var opensCamera = false
    @State private var uploadLimit: UploadLimit?

    private enum Picker: String, Identifiable {
        case game, catalog
        var id: Self { self }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                asked
                written
                note.padding(.top, OnvoSpacing.xl)
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.md)
        }
        .scrollDismissesKeyboard(.interactively)
        .readableWidth()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            ComposerTools(tools: answer.attachment == nil && !answer.isBusy ? [.photo, .game, .catalog] : [], space: answer.space,
                          onPick: pick, onCamera: { opensCamera = true })
        }
        .composerBar(tr("inbox.question.reply"), action: tr(answer.isBusy ? "compose.posting" : "replyModal.publish"),
                     isReady: answer.canPublish, isBusy: answer.isBusy, canCancel: !answer.isBusy,
                     onCancel: { dismiss() }, onAction: { Task { await publish() } })
        .interactiveDismissDisabled(answer.isBusy)
        .sheet(item: $picker) { picker in
            switch picker {
            case .game: GamePicker(allowsRooms: true) { answer.attach(.game($0)) }
            case .catalog: CatalogPicker { answer.attach(.catalog($0)) }
            }
        }
        .picksPostPhoto(library: $picksPhoto, camera: $opensCamera) { answer.attach(.photo($0)) }
        .uploadLimitAlert($uploadLimit)
        .task {
            await answer.start()
            isWriting = true
        }
        .onChange(of: scene) { _, scene in if scene != .active { Task { await answer.save() } } }
        .onDisappear { Task { await answer.save() } }
    }

    // MARK: The two parts

    private var asked: some View {
        ThreadPart(isJoined: true) {
            SenderPicture(question: answer.question)
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                SenderLine(question: answer.question)
                if let text = answer.question.body, !text.isEmpty {
                    Text(verbatim: text)
                        .onvoFont(.body)
                        .foregroundStyle(OnvoColor.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .autoDirection(text)
                }
                // What came with a hidden question stays out of sight here.
                if !answer.question.flagged { QuestionMedia(question: answer.question, maxHeight: 200) }
            }
            .padding(.bottom, OnvoSpacing.xl)
        }
    }

    private var written: some View {
        ThreadPart(isJoined: false) {
            Avatar(url: model.status?.user.avatarUrl, name: model.status?.user.displayName ?? model.status?.user.username ?? "", size: 44)
        } content: {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                ComposerField(text: $answer.text, prompt: tr("replyModal.placeholder"))
                    .focused($isWriting)
                    .disabled(answer.isBusy)
                    .padding(.top, 8)
                if let attachment = answer.attachment {
                    AttachmentPreview(attachment: attachment, progress: answer.progress, onChangeGame: { picker = .game },
                                      onRemove: answer.removeAttachment)
                        .allowsHitTesting(!answer.isBusy)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { isWriting = true }
    }

    private var note: some View {
        InfoNote(tr(answer.question.isAnonymous ? "inbox.question.replyNoteAnonymous" : "inbox.question.replyNoteNamed"), icon: .globe)
    }

    private func pick(_ tool: ComposerTools.Tool) {
        switch tool {
        case .photo: picksPhoto = true
        case .game, .invite: picker = .game
        case .catalog: picker = .catalog
        }
    }

    // MARK: Publishing

    private func publish() async {
        isWriting = false
        switch await answer.publish() {
        case .published(let post): published(post)
        case .gone:
            model.inbox.forget(answer.question.id)
            toasts.error(tr("notif.unavailable"))
            dismiss()
        case .attachmentGone: toasts.error(tr("notif.unavailable"))
        case .tooFast: toasts.failure(APIError(httpStatus: 429, rawCode: "rate_limited", message: ""))
        case .full(let limit): uploadLimit = limit
        case .failed: toasts.error(tr("dm.failed"))
        }
    }

    private func published(_ post: String) {
        let route = Route.thread(postId: post, messageId: nil)
        model.inbox.forget(answer.question.id)
        model.countsMayHaveChanged()
        posts?.announce(post, api: model.api)
        Haptics.play(.success)
        toasts.success(tr("inbox.published"), action: Toast.Action(title: tr("inbox.question.viewPost")) { [router] in router.open(route) })
        dismiss()
        // The page of the question has nothing to show any more, so the post takes its place.
        let stack = router.stack
        if stack.path.last == .question(messageId: answer.question.id) {
            stack.path[stack.path.count - 1] = route
        } else {
            router.open(route)
        }
    }
}

/// A face with words beside it. The line leads on to the next part.
private struct ThreadPart<Face: View, Content: View>: View {
    let isJoined: Bool
    @ViewBuilder let face: Face
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .top, spacing: OnvoSpacing.md) {
            face
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(alignment: .topLeading) {
            if isJoined {
                Capsule()
                    .fill(OnvoColor.hairline)
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
                    .padding(.top, 50)
                    .padding(.bottom, 6)
                    .padding(.leading, 21)
                    .accessibilityHidden(true)
            }
        }
    }
}

#if DEBUG
#Preview("Answer") {
    Color.clear.sheet(isPresented: .constant(true)) { AnswerSheet(question: InboxSamples.question) }.previewsApp()
}

#Preview("Answer, named, Arabic") {
    Color.clear.sheet(isPresented: .constant(true)) { AnswerSheet(question: InboxSamples.named) }
        .environment(\.layoutDirection, .rightToLeft)
        .previewsApp()
}
#endif
