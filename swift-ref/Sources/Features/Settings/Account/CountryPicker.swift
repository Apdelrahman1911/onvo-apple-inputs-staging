import SwiftUI

/// Countries by name in the language of the app.
enum CountryNames {
    @MainActor static func name(_ country: OnvoCountry) -> String { country.name(in: L.shared.locale) }
    @MainActor static func name(_ code: String) -> String { OnvoCountry.byCode[code].map(name) ?? code }

    /// Names that start with the text come first. English, Arabic and the code are searched as well.
    @MainActor static func matching(_ query: String, without left: Set<String> = []) -> [OnvoCountry] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let locale = L.shared.locale.format()
        let sorted = OnvoCountry.all.filter { !left.contains($0.id) }
            .sorted { name($0).compare(name($1), locale: locale) == .orderedAscending }
        guard !query.isEmpty else { return sorted }
        let found = sorted.filter {
            name($0).localizedStandardContains(query) || $0.english.localizedStandardContains(query) || $0.arabic.localizedStandardContains(query) || $0.id == query.uppercased()
        }
        let starts = found.filter { name($0).lowercased().hasPrefix(query.lowercased()) }
        return starts + found.filter { country in !starts.contains { $0.id == country.id } }
    }
}

struct CountryRow: View {
    let country: OnvoCountry
    var isSelected = false

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            CountryFlag(country, size: 24).accessibilityHidden(true)
            Text(verbatim: CountryNames.name(country)).onvoFont(.callout).foregroundStyle(OnvoColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if isSelected { Icon(.check, size: 20).foregroundStyle(OnvoColor.accent) }
        }
        .padding(.horizontal, OnvoSpacing.lg)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The country of the account. It can be changed and not emptied.
struct CountryPicker: View {
    let selected: String?
    /// True when it was saved.
    let save: (String) async -> Bool
    @State private var query = ""
    @State private var saving: String?
    @Environment(\.dismiss) private var dismiss

    private var own: OnvoCountry? { OnvoCountry.byCode[selected?.uppercased() ?? ""] }

    var body: some View {
        let countries = CountryNames.matching(query, without: query.isEmpty ? Set([own?.id].compactMap { $0 }) : [])
        VStack(spacing: 0) {
            SheetHeader(tr("settings.account.country"))
            SearchField(text: $query, prompt: tr("settings.country.search"))
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.sm)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if query.isEmpty, let own { row(own) }
                    ForEach(countries) { row($0) }
                    if countries.isEmpty { EmptyState(icon: .search, title: tr("settings.country.noResults")) }
                }
                .readableWidth()
                .padding(.bottom, OnvoSpacing.xl)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
    }

    private func row(_ country: OnvoCountry) -> some View {
        Button { choose(country.id) } label: {
            CountryRow(country: country, isSelected: country.id == own?.id && saving == nil)
                .overlay(alignment: .trailing) {
                    if saving == country.id { ProgressView().padding(.trailing, OnvoSpacing.lg) }
                }
        }
        .buttonStyle(.row)
    }

    private func choose(_ code: String) {
        guard code != own?.id else { return dismiss() }
        guard saving == nil else { return }
        saving = code
        Task {
            if await save(code) {
                Haptics.play(.success)
                dismiss()
            }
            saving = nil
        }
    }
}

#if DEBUG
#Preview("Country") { CountryPicker(selected: "JO") { _ in true } }
#endif
