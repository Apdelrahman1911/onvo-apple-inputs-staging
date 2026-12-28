import SwiftUI

/// Countries that may enter. An empty list lets everybody in.
struct RoomCountries: View {
    let codes: [String]
    /// For a room that exists already, to say why it refused.
    var control: RoomControlModel?
    let change: ([String]) -> Void
    @State private var isOpen = false
    @State private var query = ""

    var body: some View {
        ActionRow(tr("player.countries.title"),
                  value: codes.isEmpty ? tr("player.countries.everyone") : "\(codes.count)", accessory: .chevron) { isOpen = true }
            .sheet(isPresented: $isOpen) {
                NavigationStack {
                    if let control { editor.commandError(control) } else { editor }
                }
                    .presentationDetents([.large])
                    .preferredColorScheme(.dark)
            }
    }

    private var editor: some View {
        List {
            if !codes.isEmpty {
                Section {
                    ForEach(codes, id: \.self) { code in
                        if let country = PlayerText.country(code) { row(country, isChosen: true) }
                    }
                }
            }
            Section(tr("player.countries.add")) {
                ForEach(others) { row($0, isChosen: false) }
            }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always))
        .navigationTitle(tr("player.countries.title"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Text(tr("player.countries.note"))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
                .multilineTextAlignment(.center)
                .padding(OnvoSpacing.lg)
                .frame(maxWidth: .infinity)
                .background(.bar)
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button(tr("common.done")) { isOpen = false } }
        }
    }

    private var others: [OnvoCountry] {
        OnvoCountry.all
            .filter { country in
                !codes.contains(country.id) && (query.isEmpty || country.id == query.uppercased()
                    || PlayerText.countryName(country).localizedCaseInsensitiveContains(query))
            }
            .sorted { PlayerText.countryName($0).localizedCompare(PlayerText.countryName($1)) == .orderedAscending }
    }

    private func row(_ country: OnvoCountry, isChosen: Bool) -> some View {
        let name = PlayerText.countryName(country)
        return Button {
            Haptics.play(.select)
            change(isChosen ? codes.filter { $0 != country.id } : codes + [country.id])
        } label: {
            HStack(spacing: OnvoSpacing.md) {
                CountryFlag(country, size: 22)
                Text(verbatim: name).onvoFont(.callout).foregroundStyle(OnvoColor.text)
                Spacer()
                Icon(isChosen ? .closeCircle : .plus, size: 20).foregroundStyle(OnvoColor.textTertiary)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(isChosen ? tr("player.countries.remove", ["country": name]) : name)
    }
}
