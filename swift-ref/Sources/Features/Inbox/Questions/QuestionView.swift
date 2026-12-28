import SwiftUI

/// One question, received or sent. From the list it is there at once, from a push or a link it
/// loads first.
struct QuestionView: View {
    let messageId: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// The question as it was found, for as long as this page is open: archiving or answering
    /// takes it out of the lists behind it.
    @State private var kept: Kept?
    @State private var error: APIError?
    @State private var isGone = false

    private enum Kept {
        case received(Message)
        case sent(Message)
    }

    init(messageId: String) { self.messageId = messageId }

    var body: some View {
        content
            .background(OnvoColor.canvas.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .task { await find() }
            // A plan shows more about the sender, and that came with the question.
            .onChange(of: model.seesHints) { Task { await reload() } }
    }

    @ViewBuilder
    private var content: some View {
        switch known ?? kept {
        case .received(let question): ReceivedQuestionPage(question: question)
        case .sent(let question): SentQuestionPage(question: question)
        case nil:
            if isGone {
                EmptyState(art: .search, title: tr("notif.unavailable")) {
                    OnvoButton(tr("inbox.question.back"), kind: .secondary) {
                        if !model.router.clear(.question(messageId: messageId)) { dismiss() }
                    }
                }
                .frame(maxHeight: .infinity)
            } else if error != nil {
                InboxFailure { Task { await load() } }.frame(maxHeight: .infinity)
            } else {
                QuestionSkeleton()
            }
        }
    }

    private var known: Kept? {
        if let question = model.inbox.question(messageId) { return .received(question) }
        return model.inbox.sentQuestion(messageId).map(Kept.sent)
    }

    private func find() async {
        if let known { kept = known } else if kept == nil { await load() }
    }

    private func reload() async {
        if known == nil { return await load() }
        await model.inbox.refresh(.filter(.anonymous))
        await model.inbox.refresh(.folder(.archive))
    }

    private func load() async {
        error = nil
        do {
            let question = try await model.api.questions.question(id: messageId)
            kept = question.map(Kept.received)
            isGone = question == nil
        } catch {
            self.error = APIError.shown(error)
        }
    }
}

private struct QuestionSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
            SkeletonRow(avatar: 44).padding(.horizontal, -OnvoSpacing.page)
            SkeletonLine(height: 22)
            SkeletonLine(width: 220, height: 22)
            Spacer()
        }
        .skeleton()
        .padding(OnvoSpacing.page)
        .readableWidth()
        .accessibilityLabel(tr("invite.searching"))
    }
}

#if DEBUG
#Preview("Received") {
    NavigationStack { ReceivedQuestionPage(question: InboxSamples.question) }.previewsApp()
}

#Preview("Hidden") {
    NavigationStack { ReceivedQuestionPage(question: InboxSamples.hidden) }.previewsApp()
}

#Preview("Named, Arabic, large") {
    NavigationStack { ReceivedQuestionPage(question: InboxSamples.named) }
        .environment(\.layoutDirection, .rightToLeft)
        .environment(\.dynamicTypeSize, .accessibility3)
        .previewsApp()
}

#Preview("Sent") {
    NavigationStack { SentQuestionPage(question: InboxSamples.sent) }.previewsApp()
}
#endif
