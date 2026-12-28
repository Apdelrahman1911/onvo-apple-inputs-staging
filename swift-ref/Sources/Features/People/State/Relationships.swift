import Foundation
import Observation

/// Who this person follows, asked to follow or blocked in this session. By account ID.
/// A value here wins over the one a row was loaded with, so a tap on a profile shows in every
/// list behind it at once.
@MainActor @Observable
final class Relationships {
    /// The requests behind it, so that tests can answer them.
    struct Requests {
        var follow: @MainActor (_ follow: Bool, _ user: String) async throws -> FollowState
        var block: @MainActor (_ block: Bool, _ user: String) async throws -> Void
        var removeFollower: @MainActor (_ user: String) async throws -> Void
        var blocked: @MainActor () async throws -> [String]
    }

    enum Outcome: Equatable {
        case done
        /// The same change is still on its way.
        case busy
        /// They blocked the viewer, or the other way round. Never say which.
        case unavailable
        case gone
        case failed
        case cancelled
    }

    private(set) var follows: [String: FollowState] = [:]
    /// Taken out of the viewer's followers in this session.
    private(set) var removedFollowers: Set<String> = []
    /// Counts changes of the own profile, so that every place that shows it loads it again.
    private(set) var ownProfileRevision = 0

    /// Both answers are kept: an unblocked person must win over a row that still says blocked.
    private var blocks: [String: Bool] = [:]
    private var busy: Set<String> = []

    @ObservationIgnored private let requests: Requests
    @ObservationIgnored private var clock = 0
    /// When somebody was changed here, to tell older answers of the server from newer ones.
    @ObservationIgnored private var changedAt: [String: Int] = [:]
    @ObservationIgnored private var knowsBlocked = false

    init(requests: Requests) { self.requests = requests }

    convenience init(api: OnvoAPI) {
        self.init(requests: Requests(
            follow: { follow, user in
                let answer = try await api.follows.setFollowing(follow, target: user)
                return FollowState(following: answer.following, requested: answer.requested ?? false)
            },
            block: { try await api.users.setBlocked($0, userId: $1) },
            removeFollower: { try await api.follows.review(.remove, target: $0) },
            blocked: { try await api.settings.blocked().compactMap(\.targetUserId) }
        ))
    }

    // MARK: Reading

    var blocked: Set<String> { Set(blocks.filter(\.value).keys) }

    func follow(_ user: String, loaded: FollowState) -> FollowState { follows[user] ?? loaded }

    func isBlocked(_ user: String, loaded: Bool = false) -> Bool { blocks[user] ?? loaded }

    func isBusy(_ user: String) -> Bool { busy.contains(user) }

    // MARK: What the server says

    /// Ask before a request. `learn` ignores an answer that is older than a tap made since.
    var moment: Int { clock }

    /// A profile that was just loaded knows better than what was tapped here before.
    func learn(_ user: String, follow: FollowState, isBlocked: Bool, since moment: Int) {
        guard !busy.contains(user), changedAt[user, default: 0] <= moment else { return }
        if follows[user] != follow { follows[user] = follow }
        if blocks[user] != isBlocked { blocks[user] = isBlocked }
    }

    /// Search returns blocked people without saying so.
    func loadBlocked() async {
        guard !knowsBlocked else { return }
        let start = clock
        guard let users = try? await requests.blocked() else { return }
        knowsBlocked = true
        for user in users where changedAt[user, default: 0] <= start { blocks[user] = true }
    }

    // MARK: Changing

    /// Shows the tap at once. The answer of the server wins, a failure puts the old state back.
    /// Taking back a request is the same call as unfollowing.
    func setFollowing(_ follow: Bool, user: String, loaded: FollowState, isPrivate: Bool) async -> Outcome {
        let old = self.follow(user, loaded: loaded)
        return await change(user) {
            follows[user] = !follow ? FollowState.none : isPrivate ? .requested : .following
        } send: {
            let answer = try await requests.follow(follow, user)
            follows[user] = answer
        } undo: {
            follows[user] = old
        }
    }

    /// The server ends the follow in both directions, and unblocking does not bring it back.
    func setBlocked(_ block: Bool, user: String) async -> Outcome {
        let (oldBlock, oldFollow) = (blocks[user], follows[user])
        return await change(user) {
            blocks[user] = block
            if block { follows[user] = FollowState.none }
        } send: {
            try await requests.block(block, user)
        } undo: {
            blocks[user] = oldBlock
            follows[user] = oldFollow
        }
    }

    func removeFollower(_ user: String) async -> Outcome {
        await change(user) {
            removedFollowers.insert(user)
        } send: {
            try await requests.removeFollower(user)
        } undo: {
            removedFollowers.remove(user)
        }
    }

    func ownProfileChanged() { ownProfileRevision += 1 }

    private func change(_ user: String, _ show: () -> Void, send: () async throws -> Void,
                        undo: () -> Void) async -> Outcome {
        guard busy.insert(user).inserted else { return .busy }
        show()
        touch(user)
        defer { busy.remove(user) }
        do {
            try await send()
            touch(user)
            return .done
        } catch {
            undo()
            touch(user)
            return Self.outcome(error)
        }
    }

    private func touch(_ user: String) {
        clock += 1
        changedAt[user] = clock
    }

    private static func outcome(_ error: any Error) -> Outcome {
        guard let error = APIError.shown(error) else { return .cancelled }
        switch error.httpStatus {
        case 403: return .unavailable
        case 404: return .gone
        default: return .failed
        }
    }
}
