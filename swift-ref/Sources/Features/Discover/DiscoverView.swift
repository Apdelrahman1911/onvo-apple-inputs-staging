import SwiftUI

/// Discover tab: native search (people) + category browsing. No hashtags —
/// discovery is category-based. Empty search shows the category grid + suggested.
struct DiscoverView: View {
    @Environment(AppModel.self) private var model
    @Environment(ToastCenter.self) private var toasts
    @State private var query = ""
    @State private var results: [Author] = []
    @State private var suggested: [Author] = []
    @State private var searching = false

    var body: some View {
        List {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                Section(tr("discover.topics")) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 10)], spacing: 10) {
                        ForEach(Category.featured) { category in
                            NavigationLink(value: Route.category(slug: category.rawValue)) {
                                Label(tr("topic.\(category.rawValue)"), systemImage: category.symbol)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                                    .padding(.horizontal, 12)
                                    .background(OnvoColor.brand.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                if !suggested.isEmpty {
                    Section(tr("search.suggested")) {
                        ForEach(suggested) { user in FollowableUserRow(user: user) }
                    }
                }
            } else {
                if searching { ProgressView().frame(maxWidth: .infinity) }
                if !searching && results.isEmpty {
                    ContentUnavailableView.search
                } else {
                    ForEach(results) { user in FollowableUserRow(user: user) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(tr("discover.title"))
        .searchable(text: $query, prompt: tr("search.placeholder"))
        .onvoDestinations()
        .task { await loadSuggested() }
        .task(id: query) { await runSearch() }
    }

    private func loadSuggested() async {
        guard suggested.isEmpty else { return }
        suggested = (try? await model.api.users.suggested(limit: 12)) ?? []
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { results = []; searching = false; return }
        searching = true
        try? await Task.sleep(for: .milliseconds(280)) // debounce
        if Task.isCancelled { return }
        do {
            let matches = try await model.api.users.search(q, limit: 30)
            guard !Task.isCancelled else { return }
            results = matches
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            toasts.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
        searching = false
    }
}

/// A category's thread feed (`posts/category/:slug`).
struct CategoryFeedView: View {
    let slug: String
    @Environment(AppModel.self) private var model

    var body: some View {
        let api = model.api
        return ThreadFeedView(
            title: Category(rawValue: slug).map { tr("topic.\($0.rawValue)") } ?? slug.capitalized,
            emptyMessage: tr("discover.empty")
        ) { cursor in
            try await api.posts.byCategory(slug, cursor: cursor)
        }
    }
}
