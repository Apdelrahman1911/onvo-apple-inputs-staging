import SwiftUI

/// A question this person asked, and what became of it.
struct SentQuestionPage: View {
    let question: Message
    @Environment(AppModel.self) private var model
    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var confirmation: InboxConfirmation?
    private var actions = InboxActions()

    init(question: Message) { self.question = question }

    private var isAnswered: Bool { question.sentStatus?.answered == true }
    private var receipt: SentReceipt { question.sentStatus?.receipt ?? .locked }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.lg) {
                QuestionCard {
                    header
                } content: {
                    if let text = question.body, !text.isEmpty { QuestionText(text: text) }
                    QuestionMedia(question: question)
                }
                if !isAnswered {
                    GroupedSection {
                        delivery
                        ActionRow(tr("sent.unsend"), icon: model.seesHints ? .undo : .lock, isDestructive: model.seesHints) {
                            if model.seesHints { confirmation = .unsend(question) } else { actions.openPlans() }
                        }
                    }
                }
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.lg)
            .readableWidth()
        }
        .bottomActionBar(isVisible: isAnswered && question.postId != nil) {
            OnvoButton(tr("sent.viewAnswer"), kind: .glassAction, size: .large, fullWidth: true) {
                if let post = question.postId { router.open(.thread(postId: post, messageId: nil)) }
            }
        }
        .confirms($confirmation) { if !router.clear(.question(messageId: question.id)) { dismiss() } }
    }

    @ViewBuilder
    private var header: some View {
        let line = HStack(spacing: OnvoSpacing.md) {
            Avatar(url: question.author?.avatarUrl, name: question.author?.name ?? "", size: 44)
            VStack(alignment: .leading, spacing: 2) {
                MemberName(question.author?.name ?? tr("inbox.someone"), badges: question.author?.badgeMarks ?? [], style: .headline, weight: .semibold)
                    .foregroundStyle(OnvoColor.text)
                Text(verbatim: tr(isAnswered ? "sent.replied" : "inbox.pending") + " · " + QuestionTime.short(question))
                    .onvoFont(.meta)
                    .foregroundStyle(OnvoColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        if let person = question.author, !person.isGuest {
            NavigationLink(value: Route.profile(person)) { line }.buttonStyle(.pressable)
        } else {
            line
        }
    }

    @ViewBuilder
    private var delivery: some View {
        switch receipt {
        case .locked:
            ActionRow(tr("sent.seenLocked"), icon: .lock, accessory: .chevron) { actions.openPlans() }
        case .revealed(let status):
            switch status {
            case .sent: OnvoRow(tr("sent.sent"), icon: .check)
            case .delivered: OnvoRow(tr("sent.delivered"), icon: .checkDouble)
            case .seen: OnvoRow(tr("sent.seen"), icon: .eye)
            }
        }
    }
}
