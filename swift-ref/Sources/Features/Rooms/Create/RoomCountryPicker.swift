import SwiftUI

/// Whose players may come in. An empty list is for everyone.
struct RoomCountryPicker: View {
    @Binding var form: NewRoomForm
    let ownCountry: String?
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var codes: [String] { form.draft.countries }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("rooms.setup.countries"), subtitle: codes.isEmpty ? tr("rooms.setup.countries.everyone") : nil)
            SearchField(text: $query, prompt: tr("rooms.setup.countries.search")).padding(.horizontal, OnvoSpacing.page)
            if !codes.isEmpty { chips.padding(.top, OnvoSpacing.sm).transition(.opacity) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
                        Hint(tr("rooms.setup.countries.note"))
                        if let ownCountry, !codes.isEmpty, !codes.contains(ownCountry.uppercased()) {
                            Hint(tr("rooms.setup.countries.host"), icon: .info)
                        }
                    }
                    .padding(OnvoSpacing.page)
                    ForEach(countries) { country in row(country) }
                }
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .onvoAnimation(OnvoMotion.control, value: codes)
    }

    private var chips: some View {
        ChipRow {
            ForEach(codes, id: \.self) { code in
                if let country = PlayerText.country(code) {
                    let name = PlayerText.countryName(country)
                    Chip(name, isOn: true, showsClear: true) { form.toggle(country: code) }
                        .accessibilityLabel(tr("rooms.setup.countries.remove", ["country": name]))
                }
            }
        }
    }

    private var countries: [OnvoCountry] {
        let query = query.trimmingCharacters(in: .whitespaces)
        return OnvoCountry.all.filter { country in
            query.isEmpty || country.id == query.uppercased() || country.english.localizedCaseInsensitiveContains(query)
                || country.arabic.localizedCaseInsensitiveContains(query)
        }
        .sorted { PlayerText.countryName($0).localizedCompare(PlayerText.countryName($1)) == .orderedAscending }
    }

    private func row(_ country: OnvoCountry) -> some View {
        Button {
            Haptics.play(.select)
            form.toggle(country: country.id)
        } label: {
            CountryRow(country: country, isSelected: codes.contains(country.id))
        }
        .buttonStyle(.row)
    }
}
