import SwiftUI

/// Where a message is written: the field, what goes along with it, and the way to send it.
struct MessageComposer: View {
    let composer: ComposerState
    let chat: ChatModel
    @FocusState.Binding var isFocused: Bool
    let onAttach: () -> Void
    let onSend: () -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.chatLook) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            let people = composer.suggestions(among: chat.others)
            if !people.isEmpty {
                MentionList(people: people, onPick: composer.complete)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            GlassContainer {
                HStack(alignment: .bottom, spacing: OnvoSpacing.sm) {
                    if !composer.isEditing {
                        IconButton(.plus, label: tr("inbox.composer.attach"), surface: .glass, size: 44, action: onAttach)
                            .transition(.scale.combined(with: .opacity))
                    }
                    field
                }
            }
        }
        .onvoAnimation(OnvoMotion.control, value: Shape(composer, hasPeople: !composer.suggestions(among: chat.others).isEmpty))
        .keepsKeyboard()
        .onChange(of: composer.focusRequests) { isFocused = true }
    }

    /// What changes the height of the bar. Typing must not animate anything.
    private struct Shape: Equatable {
        let reply: String?, edit: String?, game: String?, hasPeople: Bool

        @MainActor init(_ composer: ComposerState, hasPeople: Bool) {
            reply = composer.reply?.id
            edit = composer.editing?.id
            game = composer.game.map { $0.id + ($0.room ?? "") }
            self.hasPeople = hasPeople
        }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 0) {
            if composer.isEditing {
                ComposerNote(title: tr("inbox.composer.editing"), text: composer.editing?.message.body ?? "", onClose: composer.cancelEdit)
            } else if let reply = composer.reply {
                ComposerNote(title: quoteName(reply), text: reply.preview, onClose: composer.dropReply)
            }
            if let game = composer.game {
                AttachedGame(game: game) { composer.attach(nil) }
                    .padding([.horizontal, .top], OnvoSpacing.sm)
                    .transition(.opacity)
            }
            HStack(alignment: .bottom, spacing: 0) {
                input
                if !chat.isDirect, !textSize.isAccessibilitySize {
                    IconButton(.mention, label: tr("inbox.composer.mention"), size: 36, action: composer.startMention)
                }
                send
            }
            if let left = composer.left {
                Text(tr("inbox.composer.left", ["count": left]))
                    .onvoFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(left == 0 ? OnvoColor.danger : OnvoColor.textSecondary)
                    .padding(.horizontal, OnvoSpacing.lg)
                    .padding(.bottom, OnvoSpacing.sm)
            }
        }
        .glass(in: RoundedRectangle.onvo(OnvoRadius.xxl))
    }

    private var input: some View {
        GrowingTextField(text: Binding { composer.text } set: { composer.type($0) },
                         prompt: tr("inbox.composer.placeholder"), lines: 1...5)
            .focused($isFocused)
            .accessibilityLabel(tr(composer.isEditing ? "inbox.composer.edit" : "inbox.composer.placeholder"))
            .padding(.leading, OnvoSpacing.lg)
            .padding(.vertical, 11)
            // Only keyboards with real keys arrive here. On the screen, return starts a new line.
            .onKeyPress(.return, phases: .down) { press in
                guard press.modifiers.isEmpty || press.modifiers == .command else { return .ignored }
                if canSend { onSend() }
                return .handled
            }
            .onKeyPress(.escape) {
                if composer.isEditing { composer.cancelEdit() } else if composer.reply != nil { composer.dropReply() } else { return .ignored }
                return .handled
            }
    }

    /// While the chat is still loading nobody knows whether it can take a message.
    private var canSend: Bool { composer.canSend && chat.isKnown }

    private var send: some View {
        Button(action: onSend) {
            Icon(composer.isEditing ? .check : .arrowUp, size: 20)
                .foregroundStyle(canSend ? look.onMine : OnvoColor.textTertiary)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .frame(width: 34, height: 34)
                .background(canSend ? look.mine[look.mine.count - 1] : OnvoColor.fill, in: Circle())
                .frame(width: OnvoSize.touch, height: OnvoSize.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle(scale: 0.9))
        .disabled(!canSend)
        .onvoAnimation(OnvoMotion.control, value: canSend)
        .accessibilityLabel(tr(composer.isEditing ? "inbox.composer.save" : "dm.send"))
    }

    private func quoteName(_ quote: ChatQuote) -> String {
        if quote.senderId == chat.viewer { return tr("inbox.message.you") }
        return quote.author ?? chat.others.first { $0.id == quote.senderId }?.name ?? tr("inbox.message.member")
    }
}

/// Above the field: the message that is being changed or answered, and a way to drop it.
struct ComposerNote: View {
    let title: String
    let text: String
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: OnvoSpacing.sm) {
            Capsule().fill(OnvoColor.ring).frame(width: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: title).onvoFont(.caption, weight: .semibold).foregroundStyle(OnvoColor.text)
                Text(verbatim: text).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            IconButton(.close, label: tr("confirm.cancel"), size: 32, action: onClose)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, OnvoSpacing.md)
        .padding(.top, OnvoSpacing.xs)
        .transition(.opacity)
    }
}

/// The game, invitation or room that goes along, small enough to keep the chat in sight.
private struct AttachedGame: View {
    let game: GameRef
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            CoverImage(game.image, title: game.title ?? "", ratio: .square, radius: OnvoRadius.md).frame(width: 48)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: game.title ?? "").onvoFont(.label).foregroundStyle(OnvoColor.text)
                Text(game.kind.label).onvoFont(.caption).foregroundStyle(OnvoColor.textSecondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            IconButton(.close, label: tr("replyModal.removeMedia"), size: 32, action: onRemove)
        }
        .padding(OnvoSpacing.xs)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.lg))
        .accessibilityElement(children: .contain)
    }
}

/// People whose name begins with what stands after "@".
private struct MentionList: View {
    let people: [Author]
    let onPick: (Author) -> Void
    @ScaledMetric(relativeTo: .subheadline) private var row: CGFloat = 46

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(people) { person in
                    Button { onPick(person) } label: {
                        HStack(spacing: OnvoSpacing.md) {
                            Avatar(url: person.avatarUrl, name: person.name, size: 30)
                            MemberName(person.name, badges: person.badgeMarks, style: .label, weight: .semibold)
                                .foregroundStyle(OnvoColor.text)
                            Text(verbatim: OnvoFormat.leftToRight("@\(person.username)"))
                                .onvoFont(.meta)
                                .foregroundStyle(OnvoColor.textSecondary)
                            Spacer(minLength: 0)
                        }
                        .lineLimit(1)
                        .padding(.horizontal, OnvoSpacing.md)
                        .frame(minHeight: OnvoSize.touch)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.row)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: min(CGFloat(people.count) * row, 190))
        .clipShape(RoundedRectangle.onvo(OnvoRadius.xl))
        .glass(in: RoundedRectangle.onvo(OnvoRadius.xl))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(tr("inbox.composer.mentions"))
    }
}
