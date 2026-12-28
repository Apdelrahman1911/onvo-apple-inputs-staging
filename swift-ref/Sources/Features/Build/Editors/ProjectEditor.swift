import SwiftUI

/// The frame of the four editors: close, undo, the form, and Save. Nothing on the project page
/// changes before the server has the edits.
struct ProjectEditor<Content: View>: View {
    let title: String
    let model: ProjectModel
    /// Runs before saving. False when something in the form has to be repaired first.
    var check: () -> Bool = { true }
    @ViewBuilder let content: () -> Content

    /// What was there when the editor opened. Closing without saving goes back to it.
    @State private var start: ProjectEdits?
    @State private var isAsking = false
    @State private var failure: ProjectFailure?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title, onClose: close)
            ScrollView {
                VStack(alignment: .leading, spacing: OnvoSpacing.xl) {
                    content().disabled(model.work != nil)
                    Text(tr("studio.edit.private")).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary)
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.sm)
                .padding(.bottom, OnvoSpacing.lg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .readableWidth()
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .bottomActionBar { bar }
        .presentationDetents([.large])
        .guardsDismissal(isDirty || model.work != nil) { close() }
        .confirmationDialog(tr("studio.edit.discard.title"), isPresented: $isAsking, titleVisibility: .visible) {
            Button(tr("studio.edit.discard.confirm"), role: .destructive) { Task { await discard() } }
            Button(tr("studio.edit.discard.keep"), role: .cancel) {}
        } message: { Text(tr("studio.edit.discard.body")) }
        .onAppear { if start == nil { start = model.edits } }
        .onvoAnimation(value: failure)
    }

    private var isDirty: Bool { start != nil && (model.edits?.form != start?.form || model.edits?.artwork != start?.artwork) }

    private var bar: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if let failure {
                Hint(tr(failure.key), icon: .alert, tone: .danger)
            } else if let work = model.work {
                Hint(StudioText.work(work)).monospacedDigit()
            } else if !NetworkStatus.shared.isOnline {
                Hint(tr("studio.error.connection"), icon: .offline, tone: .warning)
            }
            OnvoButton(tr("studio.edit.save"), kind: .glassAction, size: .large, fullWidth: true,
                       isLoading: model.work != nil) { Task { await save() } }
                .disabled(!NetworkStatus.shared.isOnline || !model.hasEdits)
        }
        .frame(maxWidth: .infinity)
    }

    private func close() {
        guard model.work == nil else { return }
        if isDirty { isAsking = true } else { dismiss() }
    }

    private func discard() async {
        if let start { model.edit { $0 = start } }
        await model.keep()
        dismiss()
    }

    private func save() async {
        guard model.work == nil else { return }
        guard check() else { return Haptics.play(.failure) }
        failure = nil
        failure = await model.save()
        if failure == nil {
            Haptics.play(.success)
            dismiss()
        } else {
            Haptics.play(.failure)
        }
    }
}

extension ProjectModel {
    /// One value of the form, for the controls of the editors.
    func binding<Value>(_ path: WritableKeyPath<ListingForm, Value>) -> Binding<Value> {
        Binding { (self.form ?? ListingForm(language: .en))[keyPath: path] } set: { value in
            self.edit { $0.form[keyPath: path] = value }
        }
    }
}

/// Title and content of one part of an editor.
struct EditorPart<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).onvoFont(.headline).foregroundStyle(OnvoColor.text).accessibilityAddTraits(.isHeader)
                if let note { Text(note).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
