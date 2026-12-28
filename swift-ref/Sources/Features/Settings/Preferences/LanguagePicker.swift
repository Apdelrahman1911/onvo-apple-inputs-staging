import SwiftUI

/// Every language the app speaks, by its own name, and by its name in the language of now.
struct LanguagePicker: View {
    let selected: AppLocale
    let choose: (AppLocale) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var languages: [AppLocale] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [selected] + AppLocale.all.filter { $0 != selected } }
        return AppLocale.all.filter { language in
            [language.name, language.name(in: selected), language.name(in: .en)].contains { $0.localizedStandardContains(query) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("appearance.language"))
            SearchField(text: $query, prompt: tr("appearance.language.search"))
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.sm)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(languages, id: \.self, content: row)
                    if languages.isEmpty { EmptyState(icon: .search, title: tr("appearance.language.noResults")) }
                }
                .readableWidth()
                .padding(.bottom, OnvoSpacing.xl)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func row(_ language: AppLocale) -> some View {
        let other = language.name(in: selected)
        return ActionRow(language.name, detail: other == language.name ? nil : other, accessory: language == selected ? .check : .none) {
            dismiss()
            if language != selected { choose(language) }
        }
    }
}

#if DEBUG
#Preview("Languages") { LanguagePicker(selected: .en) { _ in } }
#endif
