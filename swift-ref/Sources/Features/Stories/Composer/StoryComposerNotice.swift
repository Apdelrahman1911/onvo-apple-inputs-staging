import SwiftUI

/// Says before any work that there is a story already, and afterwards why the last attempt failed.
struct StoryComposerNotice: View {
    /// Mine, the oldest first.
    let live: [Story]
    let places: StoryPlaces
    /// More photos wait than there are places, since the plan or the row changed.
    let hasTooMany: Bool
    let problem: StoryProblem?
    @State private var showsPlans = false
    @Environment(AppModel.self) private var app
    @Environment(MembershipStore.self) private var membership

    var body: some View {
        VStack(spacing: OnvoSpacing.sm) {
            if hasTooMany, !places.isFull || places.replaces {
                InfoNote(tr("stories.composer.tooMany", count: places.free), icon: .alert, tone: .warning)
            } else if let problem, problem != .limit || !places.isFull {
                InfoNote(StoryShipping.text(problem, places), icon: .alert, tone: .warning,
                         actionTitle: offersPlans ? tr("stories.composer.plans") : nil) { showsPlans = true }
            }
            if places.isFull, let first = live.first { limit(first) }
        }
        // Over the composer, so the person comes back to the story.
        .plansSheet(isPresented: $showsPlans, focus: MembershipFocus(plan: .plus))
    }

    /// A plan has more room. Members who have one already get no advertisement.
    private var offersPlans: Bool {
        [.storageFull, .monthlyFull].contains(problem) && !hasPlus
    }

    private var hasPlus: Bool { membership.hasPlus || app.status?.user.plusActive == true }
    /// Only a server that counts live stories has more of them for Plus.
    private var sellsPlaces: Bool { places.limit != nil && !places.hasSeveral && !hasPlus }

    private func words(_ story: Story) -> String {
        if places.hasSeveral { return tr("stories.composer.full", count: live.count) }
        if sellsPlaces { return tr("stories.composer.plusPlaces") }
        return tr("stories.composer.limitBody", ["time": StoryTime.left(until: story.expiresAt)])
    }

    private func limit(_ story: Story) -> some View {
        VStack(alignment: .leading, spacing: OnvoSpacing.sm) {
            Label(tr(places.limit == nil ? "stories.composer.limitTitle" : "stories.composer.liveTitle"), onvo: .clock).onvoFont(.headline).foregroundStyle(OnvoColor.text)
            Text(words(story))
                .onvoFont(.meta)
                .foregroundStyle(OnvoColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: OnvoSpacing.sm, lineSpacing: OnvoSpacing.sm) {
                if sellsPlaces { OnvoButton(tr("membership.action.explorePlus"), kind: .inverse, size: .small) { showsPlans = true } }
                OnvoButton(tr("stories.composer.viewCurrent"), kind: .secondary, size: .small) {
                    app.router.show(story: StoryTarget(id: story.id, order: live.map(\.id), owner: story.user.username))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(OnvoSpacing.lg)
        .background(OnvoColor.fill, in: RoundedRectangle.onvo(OnvoRadius.xl))
    }
}
