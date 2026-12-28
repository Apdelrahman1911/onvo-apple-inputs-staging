import SwiftUI

/// Where a member writes about a game. The text stays until the server has it.
struct ReplyComposer: View {
    @Bindable var replies: RepliesModel
    let focus: FocusState<Bool>.Binding
    /// On glass at the bottom of the full list, in the flow of the game page otherwise.
    var isFloating = false
    @Environment(AppModel.self) private var app
    @Environment(AppRouter.self) private var router

    var body: some View {
        if app.isMember {
            VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                field
                if let problem { Hint(problem, icon: .alert, tone: .danger).padding(.horizontal, OnvoSpacing.xs) }
            }
            .keepsKeyboard()
            .onChange(of: replies.replyingTo?.id) { replies.keepDraft() }
            .onvoAnimation(OnvoMotion.control, value: replies.replyingTo)
            .onvoAnimation(OnvoMotion.control, value: problem)
        } else {
            OnvoButton(tr("games.replies.signIn"), icon: .comment, kind: isFloating ? .glass : .secondary, fullWidth: true) {
                router.asMember(.react) {}
            }
        }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let target = replies.replyingTo {
                HStack(spacing: OnvoSpacing.xs) {
                    Text(tr("games.replies.to", ["name": target.name]))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    IconButton(.close, label: tr("confirm.cancel"), size: 28) { replies.replyingTo = nil }
                        .foregroundStyle(OnvoColor.textSecondary)
                }
                .padding(.leading, 14)
                .frame(minHeight: 36)
            }
            HStack(alignment: .bottom, spacing: 10) {
                Avatar(url: app.status?.user.avatarUrl, name: app.status?.user.displayName ?? "", size: 32)
                    .padding(.vertical, 6)
                GrowingTextField(text: $replies.draft, prompt: tr(replies.replyingTo == nil ? "games.replies.write" : "games.replies.writeReply"))
                    .focused(focus)
                    .disabled(replies.isSending)
                    .padding(.vertical, 11)
                    .onChange(of: replies.draft) { replies.edited() }
                send
            }
            .padding(.leading, 8)
            .padding(.trailing, 2)
            if replies.charactersLeft <= 100 {
                Text(replies.charactersLeft >= 0 ? tr("games.replies.left", count: replies.charactersLeft) : "\u{2066}\(replies.charactersLeft)\u{2069}")
                    .onvoFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(replies.charactersLeft < 0 ? OnvoColor.danger : OnvoColor.textTertiary)
                    .padding(.horizontal, 50)
                    .padding(.bottom, 10)
            }
        }
        .modifier(ComposerSurface(isFloating: isFloating))
    }

    private var send: some View {
        Button { Task { await post() } } label: {
            ZStack {
                if replies.isSending {
                    ProgressView().controlSize(.small).tint(OnvoColor.onAction)
                } else {
                    Icon(.arrowUp, size: 20).foregroundStyle(replies.canSend ? OnvoColor.onAction : OnvoColor.textTertiary)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(width: 34, height: 34)
            .background(replies.canSend || replies.isSending ? OnvoColor.action : OnvoColor.fill, in: Circle())
            .frame(width: OnvoSize.touch, height: OnvoSize.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
        .onvoAnimation(OnvoMotion.control, value: replies.canSend)
        .disabled(!replies.canSend)
        .accessibilityLabel(tr("games.replies.send"))
    }

    private var problem: String? {
        switch replies.problem {
        case .parentGone: tr("games.replies.gone")
        case .failed(let error): GameFailure.text(error, else: "games.replies.failed")
        case nil: nil
        }
    }

    private func post() async {
        if await replies.send() {
            focus.wrappedValue = false
            Haptics.play(.success)
        } else {
            Haptics.play(.failure)
        }
    }
}

private struct ComposerSurface: ViewModifier {
    let isFloating: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle.onvo(OnvoRadius.card)
        if isFloating { content.glass(.regular, in: shape) } else { content.background(OnvoColor.fill, in: shape) }
    }
}
