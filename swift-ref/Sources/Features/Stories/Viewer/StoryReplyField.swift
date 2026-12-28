import SwiftUI

/// Answers a story in private. The text belongs to the story and is still there when the
/// person comes back to it.
struct StoryReplyField: View {
    let story: Story
    let playback: StoryPlayback
    @FocusState.Binding var isWriting: Bool
    @Environment(AppModel.self) private var app
    @Environment(StoryTray.self) private var tray
    @Environment(ChatOutbox.self) private var outbox
    @State private var text = ""
    @State private var isSending = false
    @State private var problem: String?
    @State private var burst: Burst?

    /// What somebody has just sent with one tap.
    private struct Burst: Equatable {
        let id = UUID()
        let emoji: String
    }

    static let quick = ["😂", "😮", "😍", "😢", "👏", "🔥", "🎉", "💯"]
    static let limit = 1000
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var left: Int { Self.limit - trimmed.apiLength }
    private var canSend: Bool { !trimmed.isEmpty && left >= 0 && !isSending }

    var body: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if isWriting, trimmed.isEmpty, !isSending { reactions.transition(.opacity.combined(with: .move(edge: .bottom))) }
            field
        }
        .overlay(alignment: .bottom) { if let burst { StoryBurst(emoji: burst.emoji) { self.burst = nil }.id(burst.id) } }
        .onvoAnimation(OnvoMotion.control, value: isWriting && trimmed.isEmpty)
    }

    /// One tap says it all.
    private var reactions: some View {
        HStack(spacing: 0) {
            ForEach(Self.quick, id: \.self) { emoji in
                Button {
                    Haptics.play(.tap)
                    text = emoji
                    Task { await deliver(burst: emoji) }
                } label: {
                    Text(verbatim: emoji).font(.system(size: 32)).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
            }
        }
        .padding(.horizontal, OnvoSpacing.xs)
        .glass(.clear, in: Capsule())
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .bottom, spacing: 0) {
                GrowingTextField(text: $text, prompt: tr("stories.private.placeholder"), lines: 1...4)
                    .focused($isWriting)
                    .disabled(isSending)
                    .padding(.vertical, 11)
                    .padding(.leading, OnvoSpacing.lg)
                    .accessibilityLabel(tr("stories.private.label"))
                if isWriting || !trimmed.isEmpty { send.transition(.scale.combined(with: .opacity)) }
            }
            if left <= 100 {
                Text(verbatim: OnvoFormat.leftToRight("\(left)"))
                    .onvoFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(left < 0 ? OnvoColor.danger : .white.opacity(0.7))
                    .padding(.leading, OnvoSpacing.lg)
                    .padding(.bottom, OnvoSpacing.sm)
                    .accessibilityLabel(tr("stories.a11y.charactersLeft", ["count": left]))
            }
            if let problem {
                Hint(problem, icon: .alert, tone: .danger).padding(.horizontal, OnvoSpacing.lg).padding(.bottom, 10)
            }
        }
        .frame(minHeight: 44)
        .background(.white.opacity(0.14), in: RoundedRectangle.onvo(22))
        .overlay { RoundedRectangle.onvo(22).strokeBorder(.white.opacity(0.12), lineWidth: 0.5).allowsHitTesting(false) }
        .contentShape(RoundedRectangle.onvo(22))
        .onvoAnimation(OnvoMotion.control, value: problem)
        .onvoAnimation(OnvoMotion.control, value: trimmed.isEmpty)
        .onChange(of: story.id, initial: true) { _, id in
            text = tray.replies[id] ?? ""
            problem = nil
        }
        .onChange(of: text) { _, text in
            tray.replies[story.id] = text.isEmpty ? nil : text
            if !text.isEmpty, !isSending { problem = nil }
        }
        .onChange(of: isSending) { _, isSending in playback.set(.sending, isSending) }
        .onDisappear { playback.set(.sending, false) }
    }

    private var send: some View {
        ZStack {
            IconButton(.arrowUp, label: tr("stories.private.send"), surface: .action, size: 34) { Task { await deliver() } }
                .opacity(isSending ? 0 : 1)
                .disabled(!canSend)
            if isSending { ProgressView().tint(.white) }
        }
    }

    private func deliver(burst emoji: String? = nil) async {
        guard canSend else { return }
        guard NetworkStatus.shared.isOnline else { return problem = tr("stories.viewer.offlineAction") }
        let story = story
        // One tap is all: the field closes and the story goes on. Later is too late, because a
        // field that was off while it had the keyboard gets it back.
        if emoji != nil { isWriting = false }
        isSending = true
        defer { isSending = false }
        do {
            // The same text goes out under the same ID, so a second attempt never arrives twice.
            try await outbox.deliver(OutboxMessage(to: .direct(story.user.id), body: trimmed), story: story.id)
            tray.replies[story.id] = nil
            if playback.current == story.id { text = "" }
            isWriting = false
            Haptics.play(.success)
            if let emoji, !UIAccessibility.isReduceMotionEnabled { burst = Burst(emoji: emoji) }
            app.toasts.success(tr("stories.private.sent"), action: .init(title: tr("invite.openChat")) { [router = app.router] in
                router.open(.direct(ChatPeer(handle: story.user.username, author: story.user)))
            })
        } catch {
            guard let status = APIError.shown(error)?.httpStatus else { return }
            Haptics.play(.failure)
            switch status {
            // Never which rule it was: that would tell somebody that they are blocked.
            case 403, 422: problem = tr("stories.private.notAccepted", ["username": story.user.username])
            case 404:
                problem = nil
                app.toasts.error(tr("stories.private.ended"))
                tray.isGone(story.id)
            default: problem = tr("stories.private.failed")
            }
        }
    }
}

/// A reaction flies up over the story and is gone.
private struct StoryBurst: View {
    let emoji: String
    let done: () -> Void
    @State private var isUp = false

    /// Where each one begins and ends, so that it looks thrown and is the same every time.
    private static let paths: [(x: CGFloat, drift: CGFloat, height: CGFloat, size: CGFloat, delay: Double)] = [
        (-120, -30, 430, 40, 0), (-70, 20, 520, 54, 0.06), (-25, -24, 380, 34, 0.12), (15, 26, 560, 62, 0.03), (60, -18, 460, 44, 0.1),
        (105, 32, 510, 50, 0.05), (140, 8, 400, 36, 0.14),
    ]

    var body: some View {
        ZStack {
            ForEach(Array(Self.paths.enumerated()), id: \.offset) { _, path in
                Text(verbatim: emoji)
                    .font(.system(size: path.size))
                    .scaleEffect(isUp ? 1 : 0.4)
                    .offset(x: path.x + (isUp ? path.drift : 0), y: isUp ? -path.height : 0)
                    .opacity(isUp ? 0 : 1)
                    .animation(.easeOut(duration: 1.5).delay(path.delay), value: isUp)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            isUp = true
            try? await Task.sleep(for: .seconds(1.8))
            done()
        }
    }
}
