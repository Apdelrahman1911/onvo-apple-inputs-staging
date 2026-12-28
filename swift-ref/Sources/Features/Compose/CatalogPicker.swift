import Observation
import SwiftUI

/// Finds the film, show or song for a post.
struct CatalogPicker: View {
    let onPick: (CatalogPick) -> Void
    @Environment(AppModel.self) private var model
    @State private var search: CatalogFinder?

    var body: some View {
        Group {
            if let search { CatalogPickerPage(search: search, onPick: onPick) } else { Color.clear }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { if search == nil { search = CatalogFinder(api: model.api.catalog) } }
    }
}

private struct CatalogPickerPage: View {
    @Bindable var search: CatalogFinder
    let onPick: (CatalogPick) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            SheetHeader(tr("media.catalog"))
            VStack(spacing: OnvoSpacing.md) {
                SegmentedPills(selection: $search.kind, choices: [
                    Choice(.movie, tr("media.movie"), icon: .film),
                    Choice(.tv, tr("media.tv"), icon: .computer),
                    Choice(.song, tr("media.song"), icon: .music),
                ], fullWidth: true, label: tr("media.catalog"))
                SearchField(text: $search.query, prompt: tr("media.search"), isLoading: search.state.isLoading,
                            focusesOnAppear: true)
            }
            .padding(.horizontal, OnvoSpacing.page)
            results
        }
        .readableWidth()
    }

    private var results: some View {
        ScrollView {
            switch search.state {
            case .idle:
                EmptyState(icon: search.kind == .song ? .music : .film, title: tr("feed.catalog.start"))
            case .loading:
                SkeletonList(6) { SkeletonRow(avatar: 52) }
            case .failed(let error):
                ErrorState(error) { search.retry() }
            case .loaded(let picks) where picks.isEmpty:
                EmptyState(art: .search, title: tr("feed.catalog.none"), message: tr("feed.catalog.noneHint"))
            case .loaded(let picks):
                LazyVStack(spacing: 0) {
                    ForEach(picks, id: \.self) { pick in
                        Button {
                            Haptics.play(.select)
                            onPick(pick)
                            dismiss()
                        } label: {
                            CatalogPickRow(pick: pick)
                                .padding(.horizontal, OnvoSpacing.page)
                                .padding(.vertical, OnvoSpacing.sm)
                        }
                        .buttonStyle(.row)
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
    }
}

/// Poster or cover, title, and who made it or when.
struct CatalogPickRow: View {
    let pick: CatalogPick

    var body: some View {
        HStack(spacing: OnvoSpacing.md) {
            RemoteImage(pick.picture) { _ in
                Icon(pick.kind.icon, size: 22)
                    .foregroundStyle(OnvoColor.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(OnvoColor.fillPressed)
            }
            // Posters stand upright, covers of songs are square.
            .frame(width: 52, height: pick.kind == .song ? 52 : 76)
            .onvoCorners(OnvoRadius.sm)
            .artEdge(OnvoRadius.sm)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: pick.title).onvoFont(.callout, weight: .semibold).foregroundStyle(OnvoColor.text).lineLimit(2)
                if let subtitle = pick.subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle).onvoFont(.meta).foregroundStyle(OnvoColor.textSecondary).lineLimit(1)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([pick.kind.spoken(pick.title), pick.subtitle].compactMap { $0 }.joined(separator: ", "))
    }
}

extension CatalogPick.Kind {
    var icon: OnvoIcon { self == .song ? .music : .film }

    @MainActor func spoken(_ title: String) -> String {
        switch self {
        case .movie: tr("feed.a11y.movie", ["title": title])
        case .tv: tr("feed.a11y.show", ["title": title])
        case .song: tr("feed.a11y.song", ["title": title])
        }
    }
}

/// Searches while somebody types, and keeps what it found for each of the three lists.
@MainActor @Observable
final class CatalogFinder {
    var kind = CatalogKind.movie { didSet { if kind != oldValue { changed(waits: false) } } }
    var query = "" { didSet { if term != Self.term(oldValue) { changed(waits: true) } } }
    private(set) var state = LoadState<[CatalogPick]>.idle

    static let shortest = 2
    static let longest = 100

    @ObservationIgnored private let api: CatalogAPI
    @ObservationIgnored private var found: [String: [CatalogPick]] = [:]
    @ObservationIgnored private var task: Task<Void, Never>?

    init(api: CatalogAPI) { self.api = api }

    private var term: String { Self.term(query) }

    private static func term(_ text: String) -> String { text.trimmed(to: longest) }

    func retry() { changed(waits: false) }

    private func changed(waits: Bool) {
        task?.cancel()
        let (kind, term) = (kind, term)
        guard term.apiLength >= Self.shortest else { return state = .idle }
        let key = kind.rawValue + "/" + term.lowercased()
        if let known = found[key] { return state = .loaded(known) }
        // Old results stay while the next word is typed, but not results of another list.
        if !waits || state.value == nil { state = .loading }
        task = Task { [api] in
            if waits { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            do {
                var seen = Set<CatalogPick>()
                let picks = try await api.search(kind, term).map(CatalogPick.init).filter { seen.insert($0).inserted }
                guard !Task.isCancelled else { return }
                found[key] = picks
                state = .loaded(picks)
            } catch {
                guard !Task.isCancelled, let error = APIError.shown(error) else { return }
                state = .failed(error)
            }
        }
    }
}
