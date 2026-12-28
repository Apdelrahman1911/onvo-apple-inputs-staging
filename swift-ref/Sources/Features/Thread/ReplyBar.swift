import Observation
import SwiftUI

/// The unsent reply of a thread: its text, whom it answers, and under which name.
@MainActor @Observable
final class ReplyBarModel {
    var text = ""
    /// Nil for the post itself.
    var target: Message?
    /// Every visit starts with the own name.
    var isAnonymous = false
    /// Opened from a reply in a list, which is not loaded yet.
    @ObservationIgnored var waitsForTarget = false
    @ObservationIgnored private var hasStarted = false

    var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var space: PostLength.Space { PostLength.space(in: text, limit: PostLength.editLimit) }

    var isReady: Bool {
        if case .over = space { return false }
        return !trimmed.isEmpty
    }

    func start(with draft: ThreadShelf.Draft) {
        guard !hasStarted else { return }
        hasStarted = true
        text = draft.text
        target = draft.target
    }

    func keep(in shelf: ThreadShelf, for post: String) {
        shelf.keep(.init(text: text, target: target), for: post)
    }

    /// The reply to send. The field is empty afterwards and can be used at once.
    func take(postID: String, postMessage: String, author: Author) -> PendingReply? {
        guard isReady else { return nil }
        let reply = PendingReply(postID: postID, parentID: target?.id ?? postMessage, body: trimmed,
                                 author: isAnonymous ? .guest : author)
        text = ""
        target = nil
        return reply
    }

    func put(back reply: PendingReply, target: Message?) {
        text = trimmed.isEmpty ? reply.body : reply.body + "\n" + text
        self.target = target
        isAnonymous = reply.isAnonymous
    }
}

/// The field at the bottom of a thread.
struct ReplyBar: View {
    @Bindable var bar: ReplyBarModel
    @FocusState.Binding var isWriting: Bool
    let canSend: Bool
    let onSend: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let target = bar.target { targetLine(target) }
            HStack(alignment: .bottom, spacing: 4) {
                IdentityAvatarButton(isAnonymous: $bar.isAnonymous, avatarUrl: app.status?.user.avatarUrl,
                                     name: app.status?.user.displayName ?? app.status?.user.username ?? "", size: 32)
                GrowingTextField(text: $bar.text, prompt: tr("compose.replyPlaceholder"),
                                 // With the keyboard up, more lines of large text would cover the thread.
                                 lines: 1...(textSize.isAccessibilitySize ? 3 : 5))
                    .focused($isWriting)
                    .padding(.vertical, 11)
                IconButton(.send, label: tr("compose.reply"), surface: .action, size: 36, action: onSend)
                    .disabled(!bar.isReady || !canSend)
            }
            .padding(4)
            notes
        }
        .glass(in: RoundedRectangle.onvo(OnvoRadius.card))
        .frame(maxWidth: OnvoSize.readable)
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.vertical, OnvoSpacing.sm)
        .frame(maxWidth: .infinity)
        .keepsKeyboard()
        .onvoAnimation(OnvoMotion.control, value: bar.isAnonymous)
    }

    private func targetLine(_ target: Message) -> some View {
        HStack(spacing: OnvoSpacing.sm) {
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("replyModal.replyingTo", ["name": PostSpeech.name(target.writer)]))
                    .onvoFont(.meta, weight: .semibold)
                    .foregroundStyle(OnvoColor.text)
                if let text = target.body, !text.isEmpty {
                    Text(verbatim: text).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            IconButton(.close, label: tr("common.close"), size: 30) {
                withOnvoAnimation(OnvoMotion.control) { bar.target = nil }
            }
        }
        .padding(.leading, OnvoSpacing.lg)
        .padding(.top, 4)
        .transition(.opacity)
    }

    @ViewBuilder
    private var notes: some View {
        if bar.isAnonymous || bar.space != .plenty {
            VStack(alignment: .leading, spacing: 2) {
                if bar.isAnonymous {
                    Text(tr("feed.thread.anonymousNote")).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
                }
                SpaceLeft(space: bar.space)
            }
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.bottom, 10)
            .transition(.opacity)
        }
    }
}

/// What a guest sees instead of the field.
struct GuestReplyBar: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.sm)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        layout {
            VStack(alignment: .leading, spacing: 1) {
                Text(tr("feed.thread.guest.title")).onvoFont(.label).foregroundStyle(OnvoColor.text)
                Text(tr("feed.thread.guest.text")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            OnvoButton(tr("rooms.signIn")) { router.asMember(.post) {} }
        }
        .padding(OnvoSpacing.lg)
        .glass(in: RoundedRectangle.onvo(OnvoRadius.card))
        .frame(maxWidth: OnvoSize.readable)
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.vertical, OnvoSpacing.sm)
        .frame(maxWidth: .infinity)
    }
}
