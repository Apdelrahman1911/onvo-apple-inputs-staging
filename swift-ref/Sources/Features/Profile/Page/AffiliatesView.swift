import SwiftUI

/// Everybody who belongs to a business, in the sheet of its badge.
struct AffiliatesView: View {
    let business: Author
    @State private var list: PagedList<Author>?
    @Environment(AppModel.self) private var app

    var body: some View {
        List {
            Group {
                if let list {
                    PeopleRows(list: list, removes: false, onRemove: { _ in }) { EmptyState(art: .people, title: tr("badge.affiliates")) }
                } else {
                    SkeletonList(8) { SkeletonRow(avatar: 44) }.padding(OnvoSpacing.page)
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .background(OnvoColor.canvas.ignoresSafeArea())
        .navigationTitle(tr("badge.affiliates"))
        .navigationBarTitleDisplayMode(.inline)
        .refreshes { await list?.refresh() }
        .task {
            guard list == nil else { return }
            let next = PagedList(app.api.users.affiliatesSource(of: business.username))
            list = next
            await next.load()
        }
    }
}
