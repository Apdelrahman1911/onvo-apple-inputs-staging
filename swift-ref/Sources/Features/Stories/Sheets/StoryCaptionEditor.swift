import SwiftUI

/// Changes the words of the own story. The address of a game at their end stays where it is.
struct StoryCaptionEditor: View {
    let story: Story
    @State private var text: String
    @State private var isSaving = false
    @State private var hasFailed = false
    @State private var asksToDiscard = false
    @FocusState private var isWriting: Bool
    @Environment(StoryTray.self) private var tray
    @Environment(\.dismiss) private var dismiss

    init(story: Story) {
        self.story = story
        _text = State(initialValue: story.words.text)
    }

    private var left: Int { StoryCaption.room(besides: story.words.link) - trimmed.apiLength }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasChanged: Bool { trimmed != story.words.text }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("stories.edit"), onClose: close)
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                    StoryCaptionField(text: $text, prompt: tr("stories.captionPlaceholder"), left: left)
                        .focused($isWriting)
                    if story.words.link != nil { Hint(tr("stories.caption.linkKept"), icon: .link) }
                    if hasFailed { Hint(tr("stories.caption.error"), icon: .alert, tone: .danger) }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.sm)
            }
            OnvoButton(tr("settings.account.save"), size: .large, fullWidth: true, isLoading: isSaving) { Task { await save() } }
                .disabled(!hasChanged || left < 0 || isSaving)
                .padding(OnvoSpacing.page)
        }
        .readableWidth()
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .guardsDismissal(hasChanged || isSaving, onAttempt: close)
        .confirmationDialog(tr("membership.link.discardTitle"), isPresented: $asksToDiscard, titleVisibility: .visible) {
            Button(tr("membership.link.discard"), role: .destructive) { dismiss() }
            Button(tr("membership.link.keepEditing"), role: .cancel) {}
        }
        .onvoAnimation(OnvoMotion.control, value: hasFailed)
        .onAppear { isWriting = true }
        .onChange(of: text) { hasFailed = false }
    }

    private func close() {
        guard !isSaving else { return }
        if hasChanged { asksToDiscard = true } else { dismiss() }
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await tray.setCaption(StoryCaption.joined(trimmed, link: story.words.link), of: story.id)
            Haptics.play(.success)
            dismiss()
        } catch {
            hasFailed = true
            Haptics.play(.failure)
        }
    }
}

/// Where the words of a story are written, with a counter when there is little room left.
struct StoryCaptionField: View {
    @Binding var text: String
    let prompt: String
    let left: Int
    var lines: ClosedRange<Int> = 3...8

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            GrowingTextField(text: $text, prompt: prompt, lines: lines)
                .autoDirection(text)
            if left <= 50 {
                Text(verbatim: OnvoFormat.leftToRight("\(left)"))
                    .onvoFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(left < 0 ? OnvoColor.danger : OnvoColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .accessibilityLabel(tr("stories.a11y.charactersLeft", ["count": left]))
            }
        }
        .padding(OnvoSpacing.lg)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
    }
}

#if DEBUG
#Preview("Caption") {
    StoryCaptionEditor(story: StorySamples.stories[1])
        .roomPreviewSetting()
}
#endif
