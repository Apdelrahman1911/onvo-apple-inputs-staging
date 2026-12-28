import Foundation
import Observation

/// The people who ask to follow, for the list of notifications, the full list and the own profile.
@MainActor @Observable
final class FollowRequestsModel {
    enum Outcome: Equatable {
        case done
        /// They took the request back before it was approved.
        case gone
        case failed
    }

    let list: PagedList<Author>
    @ObservationIgnored private let review: @MainActor (FollowsAPI.Action, String) async throws -> Void

    init(source: PageSource<Author>, review: @escaping @MainActor (FollowsAPI.Action, String) async throws -> Void) {
        list = PagedList(source)
        self.review = review
    }

    convenience init(api: OnvoAPI) {
        self.init(source: api.follows.requestsSource()) { try await api.follows.review($0, target: $1) }
    }

    /// The row leaves at once and comes back when the server did not take the answer.
    /// - Parameter badge: changes the number at the bell.
    func answer(_ person: Author, approve: Bool, badge: (Int) -> Void) async -> Outcome {
        var isGone = false
        badge(-1)
        do {
            try await list.remove(id: person.id) {
                do {
                    try await review(approve ? .approve : .decline, person.id)
                } catch let error as APIError where error.httpStatus == 404 {
                    // Declining something that is gone already is what was asked for.
                    isGone = approve
                }
            }
            return isGone ? .gone : .done
        } catch {
            badge(1)
            return .failed
        }
    }
}
