import SwiftUI

/// Where a comment is written, under the own name or as a guest.
struct StoryCommentBar: View {
    @Bindable var model: StoryCommentsModel
    @FocusState.Binding var isWriting: Bool
    let asMember: (@escaping () -> Void) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if model.isClosed {
                Hint(tr("stories.comments.ended"), icon: .clock).padding(OnvoSpacing.lg).frame(maxWidth: .infinity)
            } else if app.isMember {
                field
            } else {
                guest
            }
        }
        .frame(maxWidth: OnvoSize.readable)
        .padding(.horizontal, OnvoSpacing.md)
        .padding(.vertical, OnvoSpacing.sm)
        .keepsKeyboard()
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let target = model.target { answering(target) }
            HStack(alignment: .bottom, spacing: 4) {
                IdentityAvatarButton(isAnonymous: $model.isAnonymous, avatarUrl: app.status?.user.avatarUrl,
                                     name: app.status?.user.displayName ?? app.status?.user.username ?? "", size: 32)
                GrowingTextField(text: $model.draft, prompt: tr(model.isAnonymous ? "stories.comments.anonPlaceholder" : "stories.addComment"),
                                 lines: 1...5)
                    .focused($isWriting)
                    .padding(.vertical, 11)
                IconButton(.arrowUp, label: tr("stories.send"), surface: .action, size: 36, action: send)
                    .disabled(!model.canSend)
            }
            .padding(4)
            notes
        }
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.card))
        .onvoAnimation(OnvoMotion.control, value: model.isAnonymous)
        .onvoAnimation(OnvoMotion.control, value: model.target?.id)
        .onvoAnimation(OnvoMotion.control, value: model.problem)
    }

    private func answering(_ target: StoryComment) -> some View {
        HStack(spacing: OnvoSpacing.sm) {
            Text(tr("stories.replyingTo", ["name": target.isAnonymous ? Author.guest.name : target.author.name]))
                .onvoFont(.meta, weight: .semibold)
                .foregroundStyle(OnvoColor.textSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            IconButton(.close, label: tr("confirm.cancel"), size: 30) { model.target = nil }
        }
        .padding(.leading, OnvoSpacing.lg)
        .padding(.top, 4)
        .transition(.opacity)
    }

    @ViewBuilder
    private var notes: some View {
        if model.isAnonymous || model.charactersLeft <= 100 || model.problem != nil {
            VStack(alignment: .leading, spacing: 4) {
                if model.isAnonymous {
                    Text(tr("stories.comments.anonNote")).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
                }
                switch model.problem {
                case .parentGone: Hint(tr("stories.comments.parentGone"), icon: .alert, tone: .danger)
                case .tooFast: Hint(tr("toast.rateLimited"), icon: .clock, tone: .danger)
                case nil: EmptyView()
                }
                if model.charactersLeft <= 100 {
                    Text(verbatim: OnvoFormat.leftToRight("\(model.charactersLeft)"))
                        .onvoFont(.caption)
                        .monospacedDigit()
                        .foregroundStyle(model.charactersLeft < 0 ? OnvoColor.danger : OnvoColor.textSecondary)
                        .accessibilityLabel(tr("stories.a11y.charactersLeft", ["count": model.charactersLeft]))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, OnvoSpacing.lg)
            .padding(.bottom, 10)
            .transition(.opacity)
        }
    }

    private var guest: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: OnvoSpacing.sm)) : AnyLayout(HStackLayout(spacing: OnvoSpacing.md))
        return layout {
            Text(tr("stories.guest.prompt"))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            OnvoButton(tr("auth.login.submit")) { asMember {} }
        }
        .padding(OnvoSpacing.lg)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.card))
    }

    private func send() {
        model.send()
        Haptics.play(.tap)
    }
}
