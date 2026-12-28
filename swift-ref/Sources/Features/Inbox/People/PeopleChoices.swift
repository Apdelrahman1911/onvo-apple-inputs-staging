import SwiftUI

/// The people a sheet offers: recent and suggested ones, or what the search found.
struct PeopleChoices<Row: View>: View {
    let people: PeoplePickerModel
    /// What to do when nobody fits.
    var hint: String?
    @ViewBuilder let row: (Author) -> Row

    var body: some View {
        if let found = people.found {
            switch found {
            case .loaded(let rows) where rows.isEmpty && !people.isSearching:
                EmptyState(icon: .search, title: tr("inbox.new.none"), message: hint)
            case .loaded(let rows):
                ForEach(rows) { row($0) }
            case .failed:
                failure
            case .idle, .loading:
                waiting
            }
        } else {
            section("inbox.new.recent", people.recent)
            section("inbox.new.suggested", people.others)
            if people.recent.isEmpty && people.others.isEmpty {
                switch people.suggested {
                case .idle, .loading: waiting
                case .failed: failure
                case .loaded: EmptyState(icon: .people, title: tr("inbox.new.none"), message: hint)
                }
            }
        }
    }

    private var waiting: some View {
        SkeletonList(6) { SkeletonRow(avatar: 44) }
            .padding(.horizontal, -OnvoSpacing.page)
            .padding(.top, OnvoSpacing.md)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("invite.searching"))
    }

    private var failure: some View {
        EmptyState(icon: .offline, title: tr("inbox.new.error")) {
            OnvoButton(tr("dm.retry"), icon: .refresh, kind: .secondary, task: { await people.retry() })
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ rows: [Author]) -> some View {
        if !rows.isEmpty {
            Text(tr(title))
                .onvoFont(.headline)
                .foregroundStyle(OnvoColor.text)
                .padding(.top, OnvoSpacing.lg)
                .padding(.bottom, OnvoSpacing.xs)
                .accessibilityAddTraits(.isHeader)
            ForEach(rows) { row($0) }
        }
    }
}
