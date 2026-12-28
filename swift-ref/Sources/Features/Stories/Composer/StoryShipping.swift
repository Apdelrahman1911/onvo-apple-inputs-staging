import UIKit

/// Publishes after the composer has closed, and tells how it went wherever the person is then.
@MainActor
enum StoryShipping {
    /// Why the draft came back, for the composer that opens next.
    private static var problem: StoryProblem?

    static func takeProblem() -> StoryProblem? {
        defer { problem = nil }
        return problem
    }

    static func send(_ parcel: StoryParcel, app: AppModel) {
        let session = app.session, toasts = app.toasts, router = app.router
        let me = app.status?.user.id
        // Before the request, so that no late answer can delete the draft of a story made since.
        let turn = DraftTurn.next()
        let time = PublishTime()
        Task {
            defer { time.end() }
            let outcome = await session.stories.publisher.publish(parcel, tray: session.stories, me: me)
            // Another account is on now. Its owner has nothing to do with this.
            guard app.session === session else { return }
            switch outcome {
            case .busy: break
            case .published:
                await StoryDraftStore.shared.remove(turn: turn)
                Haptics.play(.success)
                toasts.success(tr("stories.added"))
            case .failed(let reason):
                problem = reason
                // The plan is another one than the composer thought.
                if reason == .needsPlan { await session.membership.refresh() }
                let places = session.membership.storyPlaces(live: session.stories.own(me).count)
                toasts.show(Toast(title: text(reason, places), style: .error, action: .init(title: tr("stories.viewer.retry")) {
                    router.present(.composeStory(StoryDraft()))
                }))
            }
        }
    }

    static func text(_ problem: StoryProblem, _ places: StoryPlaces) -> String {
        guard NetworkStatus.shared.isOnline else { return tr("stories.composer.offline") }
        return switch problem {
        case .uploadFailed: tr("stories.composer.uploadError")
        case .photoFailed(let index): tr("stories.composer.photoUploadError", ["n": index + 1])
        case .tooMany(let free): tr("stories.composer.tooMany", count: free)
        case .needsPlan: tr("stories.composer.needsPlan")
        case .seriesOff: tr("stories.composer.seriesOff")
        case .storageFull: tr("stories.composer.storageFull")
        case .monthlyFull: tr("stories.composer.monthlyFull")
        case .limit where places.limit != nil && places.live > 0: tr("stories.composer.full", count: places.live)
        case .limit: tr("stories.composer.limitUnknown")
        case .roomGone: tr("stories.composer.roomGone")
        case .roomClosed: tr("stories.composer.roomClosed")
        case .gameGone: tr("stories.composer.gameGone")
        case .soloOnly: tr("stories.composer.soloOnly")
        case .roomsDown: tr("stories.composer.roomsDown")
        case .tooFast: tr("toast.rateLimited")
        case .other: tr("stories.composer.error")
        }
    }

    /// The next person has nothing to do with it.
    static func forgetProblem() { problem = nil }
}
