import SwiftUI

/// Whom to ask into the crew. Anybody can be asked, at once. Somebody without Plus gets to it when they want to join, and the
/// leader can give it to them right here.
struct CrewInviteSheet: View {
    /// Those who are in the crew, and those who were asked already.
    let members: Set<String>
    let invited: Set<String>
    /// A business that ONVO has confirmed gives its logo to everybody. In a crew people need Plus.
    let needsPlan: Bool
    @Environment(AppModel.self) private var app
    @State private var people: PeoplePickerModel?
    @State private var asked: Set<String> = []
    @State private var busy: String?
    @State private var problem: String?
    @State private var gifted: Author?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(tr("crew.invite"))
            if let people { choices(people) } else { Spacer() }
        }
        .background(OnvoColor.sheet.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { if people == nil { people = PeoplePickerModel(inbox: app.inbox, relationships: app.session.people) } }
        .sheet(item: $gifted) { GiftSheet(person: $0) }
    }

    private func choices(_ people: PeoplePickerModel) -> some View {
        @Bindable var people = people
        return VStack(spacing: 0) {
            SearchField(text: $people.query, prompt: tr("inbox.group.search"), isLoading: people.isSearching)
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.vertical, OnvoSpacing.sm)
            if let problem { Hint(problem, icon: .alert, tone: .danger).padding(.horizontal, OnvoSpacing.page).transition(.opacity) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    PeopleChoices(people: people) { person in
                        PersonRow(person: person, onOpen: { tapped(person) }) { state(person) }
                    }
                }
                .padding(.horizontal, OnvoSpacing.page)
                .padding(.bottom, OnvoSpacing.xl)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .readableWidth()
        .onvoAnimation(OnvoMotion.control, value: problem)
        .task { await people.start() }
    }

    @ViewBuilder
    private func state(_ person: Author) -> some View {
        if isKnown(person), needsPlan, !person.hasPlan, !app.session.gifts.prices.isEmpty {
            OnvoButton(tr("crew.gift"), icon: .gift, kind: .secondary, size: .small) { gifted = person }
        } else if isKnown(person) {
            HStack(spacing: 5) {
                Icon(.check, size: 16)
                Text(tr(members.contains(person.id) ? "crew.title" : "crew.invited")).onvoFont(.meta)
            }
            .foregroundStyle(OnvoColor.textSecondary)
        } else {
            OnvoButton(tr("crew.ask"), kind: .secondary, size: .small, isLoading: busy == person.id) { tapped(person) }
        }
    }

    private func isKnown(_ person: Author) -> Bool { members.union(invited).union(asked).contains(person.id) }

    private func tapped(_ person: Author) {
        guard busy == nil, !isKnown(person) else { return }
        problem = nil
        invite(person)
    }

    private func invite(_ person: Author) {
        busy = person.id
        Task {
            defer { busy = nil }
            do {
                _ = try await app.api.crew.invite(person.id)
                asked.insert(person.id)
                Haptics.play(.success)
            } catch {
                guard let error = APIError.shown(error) else { return }
                Haptics.play(.failure)
                problem = switch error.httpStatus {
                case 403: tr("crew.invite.closed", ["name": person.name])
                case 409: tr("crew.invite.full")
                default: tr("inbox.message.failed")
                }
            }
        }
    }
}
