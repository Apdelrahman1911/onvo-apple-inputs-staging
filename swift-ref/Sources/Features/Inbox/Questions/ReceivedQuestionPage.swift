import SwiftUI

/// A question somebody asked this person: the words, and the ways to deal with them.
struct ReceivedQuestionPage: View {
    let question: Message
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    /// Only for this visit. The next one starts covered again.
    @State private var isShown = false
    @State private var isAnswering = false
    @State private var showsHints = false
    @State private var sharing: ShareItem?
    @State private var confirmation: InboxConfirmation?
    @State private var blocking: Author?
    private var actions = InboxActions()

    init(question: Message) { self.question = question }

    private var isHidden: Bool { question.flagged && !isShown }
    /// Nil for somebody without a name.
    private var sender: Author? { question.isAnonymous ? nil : question.author }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                QuestionCard {
                    header
                } content: {
                    if isHidden {
                        HiddenQuestion(reason: question.flaggedReason, onShow: { withOnvoAnimation(OnvoMotion.layout) { isShown = true } },
                                       onReport: { actions.report(question) })
                    } else {
                        if let text = question.body, !text.isEmpty { QuestionText(text: text) }
                        QuestionMedia(question: question)
                    }
                }
                if !isHidden { ways }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.lg)
            .readableWidth()
        }
        .bottomActionBar(isVisible: !isHidden) {
            OnvoButton(tr("inbox.question.reply"), icon: .reply, kind: .glassAction, size: .large, fullWidth: true) { isAnswering = true }
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { menu.tint(OnvoColor.text) } }
        .sheet(isPresented: $isAnswering) { AnswerSheet(question: question) }
        .sheet(isPresented: $showsHints) { SenderHintsSheet(question: question) }
        .sheet(item: $sharing) { ShareSheet(item: $0) }
        .confirms($confirmation) { close() }
        .confirmsBlock($blocking)
        .task {
            // A question counts as seen when somebody looked at it, not when a push flashed by.
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await model.inbox.markSeen(question)
        }
    }

    @ViewBuilder
    private var header: some View {
        let line = HStack(spacing: OnvoSpacing.md) {
            SenderPicture(question: question, size: 44)
            SenderLine(question: question, isPrivate: true)
        }
        if let sender, !sender.isGuest {
            NavigationLink(value: Route.profile(sender)) { line }.buttonStyle(.pressable)
        } else {
            line
        }
    }

    private var ways: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            // A nameless picture has nothing to offer here.
            if hasWays {
                GroupedSection {
                    if let sender, !sender.isGuest {
                        ActionRow(tr("inbox.question.messageSender", ["username": sender.username]), icon: .chat, accessory: .chevron) {
                            router.open(.direct(ChatPeer(sender)))
                        }
                    }
                    if let text = question.body, !text.isEmpty, let me = model.status?.user, let name = me.username {
                        ActionRow(tr("inbox.question.shareImage"), icon: .image) {
                            // Takes the text alone, so the sender can not end up on the picture.
                            sharing = .question(text, to: Author(id: me.id, username: name, displayName: me.displayName, avatarUrl: me.avatarUrl))
                        }
                    }
                    if question.flagged {
                        ActionRow(tr("inbox.question.hide"), icon: .eyeOff) { withOnvoAnimation(OnvoMotion.layout) { isShown = false } }
                    }
                }
            }
            InfoNote(note, icon: .globe)
        }
    }

    private var hasWays: Bool { question.flagged || question.body?.isEmpty == false || sender.map { !$0.isGuest } == true }

    private var note: String {
        guard let sender else { return tr("inbox.question.publicNote") }
        return tr("replyModal.replyingTo", ["name": sender.name, "username": sender.username])
    }

    private func close() {
        if !router.clear(.question(messageId: question.id)) { dismiss() }
    }

    // MARK: Menu

    private var menu: some View {
        Menu {
            let isArchived = model.inbox.isArchived(question)
            Button {
                actions.setArchived(!isArchived, question)
                close()
            } label: { Label(tr(isArchived ? "inbox.unarchive" : "inbox.archive"), onvo: isArchived ? .unarchive : .archive) }
            if question.isAnonymous, !isHidden, let hint = question.senderHint {
                Button { showsHints = true } label: { Label(tr("inbox.senderInfo.title"), onvo: hint == .locked ? .lock : .mapPin) }
            }
            QuestionSenderItems(question: question) { blocking = $0 }
            Button { actions.report(question) } label: { Label(tr("inbox.report"), onvo: .flag) }
            Divider()
            DangerButton(tr("inbox.delete"), onvo: .trash) { confirmation = .delete(question) }
        } label: {
            Label(tr("inbox.list.options"), onvo: .more)
        }
    }
}

/// Stands in for a question that may be harmful. It never gets the words it covers.
private struct HiddenQuestion: View {
    let reason: String?
    let onShow: () -> Void
    let onReport: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
            Icon(.shield, filled: true, size: 28)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .foregroundStyle(OnvoColor.text)
                .frame(width: 56, height: 56)
                .background(OnvoColor.fillPressed, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(tr("inbox.row.hidden")).onvoFont(.title2).foregroundStyle(OnvoColor.text)
                Text(tr(reason == "harassment" ? "inbox.question.hiddenHarassment" : "inbox.question.hiddenOther"))
                    .onvoFont(.callout)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            FlowLayout(spacing: OnvoSpacing.sm) {
                OnvoButton(tr("inbox.question.show"), icon: .eye, kind: .secondary, action: onShow)
                OnvoButton(tr("inbox.report"), icon: .flag, kind: .plain, action: onReport)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
