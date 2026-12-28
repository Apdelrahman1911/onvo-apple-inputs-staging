import SwiftUI

struct BlockedWordsView: View {
    let words: BlockedWords
    @State private var text = ""
    @State private var problem: BlockedWords.Problem?
    @FocusState private var isFocused: Bool
    private var settings = SettingsActions()

    init(words: BlockedWords) { self.words = words }

    var body: some View {
        SettingsPage(tr("settings.safety.blockedWords")) {
            Text(tr("settings.words.text")).onvoFont(.callout).foregroundStyle(OnvoColor.textSecondary)
            if words.state.error != nil {
                // Saving now would replace a list that nobody can see.
                SettingsFailure(tr("settings.words.error")) { await words.load() }
            } else if words.state.value == nil {
                SettingsSkeleton(groups: [3])
            } else {
                field
                list
            }
        }
        .task { if words.state.value == nil { await words.load() } }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            OnvoTextField(tr("settings.safety.blockedWords"), text: $text, prompt: tr("settings.words.placeholder"), error: problem.map(message))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.done)
                .focused($isFocused)
                .onSubmit(add)
                .onChange(of: text) { problem = nil }
            HStack {
                if words.words.count >= 150 {
                    Text(tr("settings.words.count", ["count": words.words.count, "max": BlockedWords.limit]))
                        .onvoFont(.meta)
                        .foregroundStyle(OnvoColor.textSecondary)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
                OnvoButton(tr("settings.safety.addWord"), icon: .plus, size: .small, isLoading: words.isSaving, action: add)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        if words.words.isEmpty {
            EmptyState(icon: .text, title: tr("settings.words.emptyTitle"), message: tr("settings.words.emptyText"))
                .frame(maxWidth: .infinity)
        } else {
            FlowLayout(spacing: OnvoSpacing.sm) {
                ForEach(words.words, id: \.self) { word in
                    Button { remove(word) } label: {
                        HStack(spacing: 6) {
                            Text(verbatim: word).onvoLabelFont(.label).lineLimit(2)
                            Icon(.close, size: 14).foregroundStyle(OnvoColor.textSecondary)
                        }
                        .foregroundStyle(OnvoColor.text)
                        .padding(.horizontal, 14)
                        .frame(minHeight: OnvoSize.touch)
                        .background(OnvoColor.fill, in: RoundedRectangle.onvo(22))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(tr("settings.safety.removeWord", ["word": word]))
                }
            }
            .disabled(words.isSaving)
            .onvoAnimation(value: words.words)
        }
    }

    private func message(_ problem: BlockedWords.Problem) -> String {
        switch problem {
        case .short: tr("settings.words.short")
        case .duplicate: tr("settings.words.duplicate")
        case .limit: tr("settings.words.limit", ["count": BlockedWords.limit])
        }
    }

    /// The keyboard stays, because words come in groups.
    private func add() {
        let typed = text
        isFocused = true
        guard !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, words.canEdit else { return }
        Task {
            await settings.run({
                problem = try await words.add(typed)
                guard problem == nil else { return }
                if text == typed { text = "" }
                Haptics.play(.tap)
            }, failure: "settings.words.saveError")
        }
    }

    private func remove(_ word: String) {
        Task { await settings.run({ try await words.remove(word) }, failure: "settings.words.saveError") }
    }
}

#if DEBUG
#Preview("Blocked words") { NavigationStack { BlockedWordsView(words: BlockedWords(api: AppModel().api)) }.previewsApp() }
#endif
