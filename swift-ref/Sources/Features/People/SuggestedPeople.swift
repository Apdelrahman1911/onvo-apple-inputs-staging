import SwiftUI

/// People to follow: like one profile, or in general when there is nobody like it.
struct SuggestedPeople: Equatable {
    var people: [Author]
    let isSimilar: Bool

    @MainActor var title: String { tr(isSimilar ? "people.similar" : "people.suggested") }

    /// Nil without an account, or when there is nobody.
    static func load(similarTo user: String, api: OnvoAPI) async -> SuggestedPeople? {
        guard let similar = try? await api.users.suggested(limit: 24, similarTo: user) else { return nil }
        if !similar.isEmpty { return SuggestedPeople(people: similar, isSimilar: true) }
        guard let others = try? await api.users.suggested(limit: 8), !others.isEmpty else { return nil }
        return SuggestedPeople(people: others, isSimilar: false)
    }
}

/// The rail under the buttons of a profile that was just followed.
struct SuggestedRail: View {
    let suggested: SuggestedPeople
    let onAll: () -> Void

    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 148
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.md) {
            SectionHeader(suggested.title, actionTitle: tr("people.seeAll"), action: onAll)
                .padding(.horizontal, OnvoSpacing.page)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: OnvoSpacing.feed) {
                    ForEach(suggested.people.prefix(12)) { SuggestedCard(person: $0, width: min(width, 240)) }
                }
            }
            .contentMargins(.horizontal, OnvoSpacing.page, for: .scrollContent)
        }
    }
}

private struct SuggestedCard: View {
    let person: Author
    let width: CGFloat

    var body: some View {
        VStack(spacing: OnvoSpacing.md) {
            NavigationLink(value: Route.profile(person)) {
                VStack(spacing: OnvoSpacing.sm) {
                    Avatar(url: person.avatarUrl, name: person.name, size: 64)
                    VStack(spacing: 1) {
                        MemberName(person.name, badges: person.badgeMarks, style: .callout, weight: .semibold)
                            .foregroundStyle(OnvoColor.text)
                        Text(verbatim: OnvoFormat.leftToRight("@\(person.username)"))
                            .onvoFont(.meta)
                            .foregroundStyle(OnvoColor.textSecondary)
                    }
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.pressable)
            FollowControl(person)
        }
        .padding(OnvoSpacing.md)
        .frame(width: width)
        .cardSurface()
    }
}

/// The whole list, with a field that filters it. It does not search ONVO.
struct SuggestedPeopleSheet: View {
    let suggested: SuggestedPeople

    @Environment(AppRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    private var actions = PeopleActions()
    /// Somebody followed in here stays in the list as "Following".
    @State private var offered: [Author]?

    init(suggested: SuggestedPeople) { self.suggested = suggested }

    var body: some View {
        let people = PeopleSearch.filtered(offered ?? [], by: text)
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(people) { person in
                        PersonRow(person: person, onOpen: { open(person) }) { FollowControl(person) }
                            .personMenu(person) { dismiss() }
                    }
                }
                .peopleColumn()
                .padding(.bottom, OnvoSpacing.xl)
                if people.isEmpty, offered != nil {
                    EmptyState(art: .people, title: tr("people.none"), message: tr("people.noneHint"))
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .background(OnvoColor.sheet.ignoresSafeArea())
            .navigationTitle(suggested.title)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(tr("people.search")))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(onvo: .close) }
                        .tint(OnvoColor.text)
                        .accessibilityLabel(tr("common.close"))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            guard offered == nil else { return }
            offered = PeopleSuggestions.offered(suggested.people, viewer: actions.viewer,
                                                isBlocked: actions.isBlocked, follow: actions.state)
        }
    }

    private func open(_ person: Author) {
        dismiss()
        router.open(.profile(person))
    }
}
