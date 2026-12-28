import SwiftUI

/// What stands between the posts on a phone, beside them where an iPad has the space: open rooms
/// and people to follow.
struct HomeSide: View {
    let model: HomeModel
    let onAllPeople: () -> Void

    static let width: CGFloat = 340
    /// The posts keep their full column next to it.
    static let minimumPage: CGFloat = OnvoSize.readable + width + OnvoSpacing.xl

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OnvoSpacing.section) {
                RoomRail(game: nil)
                if let suggested = model.suggested { people(suggested) }
            }
            .padding(.vertical, OnvoSpacing.lg)
        }
        .scrollIndicators(.hidden)
    }

    private func people(_ suggested: SuggestedPeople) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.xs) {
            SectionHeader(suggested.title, actionTitle: tr("people.seeAll"), action: onAllPeople)
            ForEach(suggested.people.prefix(6)) { person in
                PersonRow(person: person) { FollowControl(person) }.personMenu(person)
            }
        }
        .padding(.horizontal, OnvoSpacing.page)
    }
}
