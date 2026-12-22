import SwiftUI

struct CatalogButton: View {
    @Binding var selection: CatalogItem?
    @State private var showing = false

    var body: some View {
        HStack {
            Button { showing = true } label: {
                if let item = selection {
                    CatalogLabel(title: item.title, subtitle: item.subtitle, artwork: item.imageUrl ?? item.posterUrl)
                } else {
                    Label(tr("media.catalog"), systemImage: "music.note.tv").font(.subheadline)
                }
            }
            if selection != nil {
                Spacer()
                Button { selection = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .accessibilityLabel(tr("replyModal.removeMedia"))
            }
        }
        .sheet(isPresented: $showing) {
            CatalogSearch { item in selection = item; showing = false }
        }
    }
}

private struct CatalogSearch: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var kind = CatalogKind.movie
    @State private var query = ""
    @State private var results: [CatalogItem] = []
    @State private var loading = false
    @State private var failed = false
    @State private var retry = 0
    let select: (CatalogItem) -> Void

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack {
                Picker(tr("media.catalog"), selection: $kind) {
                    ForEach(CatalogKind.allCases, id: \.self) { option in
                        Text(tr("media.\(option.rawValue)")).tag(option)
                    }
                }
                .pickerStyle(.segmented).padding(.horizontal)
                List(results) { item in
                    Button { select(item) } label: {
                        CatalogLabel(title: item.title, subtitle: item.subtitle, artwork: item.imageUrl ?? item.posterUrl)
                    }.buttonStyle(.plain)
                }
                .listStyle(.plain)
                .overlay {
                    if loading { ProgressView() }
                    else if failed { Button(tr("timeline.retry")) { retry += 1 } }
                    else if term.count >= 2 && results.isEmpty { ContentUnavailableView.search }
                }
            }
            .navigationTitle(tr("media.catalog"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("common.cancel")) { dismiss() } } }
            .searchable(text: $query, prompt: tr("media.search"))
            .task(id: "\(kind.rawValue)-\(retry)-\(term)") {
                failed = false
                results = []
                loading = term.count >= 2
                guard loading else { return }
                do {
                    try await Task.sleep(for: .milliseconds(350))
                    let rows = try await model.api.posts.catalog(kind, query: term)
                    guard !Task.isCancelled else { return }
                    results = rows
                } catch {
                    guard !Task.isCancelled else { return }
                    failed = true
                }
                loading = false
            }
        }
    }
}
