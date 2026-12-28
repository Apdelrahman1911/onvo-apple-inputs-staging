import SwiftUI

/// Changes the text of an own post or reply. Attachment, audience and topic stay as they are.
struct EditSheet: View {
    private let message: Message
    @State private var text: String
    @State private var isSaving = false
    @State private var asksAboutChanges = false
    @FocusState private var isWriting: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.postChanges) private var changes
    @Environment(\.dismiss) private var dismiss

    init(message: Message) {
        self.message = message
        let original = message.body ?? ""
        _text = State(initialValue: EditDrafts.text(for: message.id, original: original) ?? original)
    }

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasChanged: Bool { trimmed != (message.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private var space: PostLength.Space { PostLength.space(in: text, limit: PostLength.editLimit) }

    private var canSave: Bool {
        if case .over = space { return false }
        return hasChanged && !trimmed.isEmpty && !isSaving
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.md) {
                ComposerField(text: $text, prompt: tr("compose.placeholder")).focused($isWriting)
                SpaceLeft(space: space)
            }
            .padding(.horizontal, OnvoSpacing.page)
            .padding(.vertical, OnvoSpacing.md)
            .disabled(isSaving)
        }
        .scrollDismissesKeyboard(.interactively)
        .readableWidth()
        .composerBar(tr(message.isComment ? "feed.menu.editReply" : "postMenu.edit"), action: tr("settings.account.save"),
                     isReady: canSave, isBusy: isSaving, canCancel: !isSaving, onCancel: cancel, onAction: save)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
        .guardsDismissal(hasChanged || isSaving) { if !isSaving { asksAboutChanges = true } }
        .confirmationDialog(tr("editProfile.discard.title"), isPresented: $asksAboutChanges, titleVisibility: .visible) {
            Button(tr("editProfile.discard.action"), role: .destructive) { close() }
            Button(tr("editProfile.discard.keep"), role: .cancel) {}
        }
        .onAppear { isWriting = true }
        .onChange(of: text) { EditDrafts.keep(text, for: message.id, original: message.body ?? "") }
    }

    private func cancel() {
        if hasChanged { asksAboutChanges = true } else { close() }
    }

    /// Nothing of this is wanted any more.
    private func close() {
        EditDrafts.forget(message.id)
        dismiss()
    }

    private func save() {
        isSaving = true
        Task { [app, changes, dismiss, message, text = trimmed] in
            defer { isSaving = false }
            do {
                try await app.api.posts.edit(messageId: message.id, body: text)
                EditDrafts.forget(message.id)
                changes?.post(.edited(messageID: message.id, text: text))
                Haptics.play(.success)
                app.toasts.success(tr("postMenu.edited"))
                dismiss()
            } catch let error as APIError where error.httpStatus == 404 {
                EditDrafts.forget(message.id)
                changes?.postGone(message)
                app.toasts.error(tr("notif.unavailable"))
                dismiss()
            } catch {
                // Saving the same text twice changes nothing, so trying again is safe.
                app.toasts.failure(error)
            }
        }
    }
}
