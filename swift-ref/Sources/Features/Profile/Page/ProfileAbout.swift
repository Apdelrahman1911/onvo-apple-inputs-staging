import SwiftUI

/// What there is to know about a person apart from what they post: their words in full, and the facts.
struct ProfileAbout: View {
    let profile: Profile
    let games: ProfileGames
    /// Only the loaded games are counted, so with more of them it is at least this many.
    let hasMoreGames: Bool

    @State private var explained: BadgeMark?

    private var bio: String { (profile.bio ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
    private var country: OnvoCountry? { OnvoCountry.byCode[profile.country?.uppercased() ?? ""] }

    private var joined: String? {
        profile.createdAt.flatMap(RelativeTime.date)?
            .formatted(.dateTime.month(.wide).year().locale(AppLocale.current.format()))
    }

    var body: some View {
        VStack(spacing: OnvoSpacing.feed) {
            if !bio.isEmpty {
                GroupedSection(tr("profile.tabs.about")) {
                    Text(verbatim: bio)
                        .onvoFont(.callout)
                        .foregroundStyle(OnvoColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .autoDirection(bio)
                        .textSelection(.enabled)
                        .padding(.horizontal, OnvoSpacing.lg)
                        .padding(.bottom, OnvoSpacing.sm)
                }
            }
            GroupedSection { facts }
        }
        .padding(.horizontal, OnvoSpacing.feed)
        .padding(.top, OnvoSpacing.feed)
        .readableWidth()
        .sheet(item: $explained) { BadgeSheet(person: profile.author, marks: profile.author.badgeMarks, shown: $0) }
    }

    @ViewBuilder
    private var facts: some View {
        if let joined { fact(.calendar, "joined", joined) }
        if !games.shown.isEmpty { fact(.games, "games", number(games.shown.count)) }
        if games.plays > 0 { fact(.play, "plays", number(games.plays)) }
        if let gender = profile.gender {
            fact(.person, "gender", tr(gender == "male" ? "settings.account.genderMale" : "settings.account.genderFemale"))
        }
        if let country { fact(.globe, "country", country.name()) }
        if let first = profile.author.badgeMarks.first {
            Button { explained = first } label: {
                OnvoRow(tr("profile.about.badges"), icon: .verified, accessory: .chevron) {
                    HStack(spacing: 4) { ForEach(profile.author.badgeMarks) { BadgeSeal($0, size: 22) } }
                }
            }
            .buttonStyle(.row)
        }
    }

    private func number(_ count: Int) -> String { OnvoFormat.compact(count) + (hasMoreGames ? "+" : "") }

    private func fact(_ icon: OnvoIcon, _ key: String, _ value: String) -> some View {
        OnvoRow(tr("profile.about.\(key)"), icon: icon, value: value).accessibilityElement(children: .combine)
    }
}
