import SwiftUI
import Observation

/// Loads a profile + its threads, with viewer-specific access. `idOrUsername`
/// is the numeric id or @username.
@MainActor @Observable
final class ProfileModel: ThreadEngaging {
    /// Loading result. `notFound` means the API returned 404 — the account
    /// doesn't exist OR is suspended/deactivated/deleted (server hides which
    /// on purpose). `failed(msg)` is a real error we should retry from.
    enum LoadState: Equatable { case loading, loaded, notFound, failed(String) }

    private(set) var profile: Profile?
    private(set) var state: LoadState = .loading
    var threads: [Thread] = []
    private(set) var postsLoading = false
    private(set) var cursor: String?
    private(set) var postsFailed = false
    private var profileKey: String?
    private var generation = 0

    private var loadedKey: String?

    func loadIfNeeded(_ api: OnvoAPI, idOrUsername: String, currentUserId: String?) async {
        guard loadedKey != idOrUsername else { return }
        await load(api, idOrUsername: idOrUsername, currentUserId: currentUserId)
    }

    func load(_ api: OnvoAPI, idOrUsername: String, currentUserId: String?) async {
        loadedKey = nil
        generation += 1
        let request = generation
        if idOrUsername != profileKey {
            profileKey = idOrUsername
            state = .loading
            profile = nil
            threads = []
        }
        cursor = nil
        postsLoading = true
        postsFailed = false
        defer { if request == generation { postsLoading = false } }

        do {
            var p = try await api.users.profile(idOrUsername: idOrUsername)
            guard request == generation else { return }
            p.isSelf = p.id == currentUserId
            profile = p
            state = .loaded
            if p.isLocked || p.isMuted {
                threads = []
            } else {
                await fetchPage(api, userId: p.id, after: nil, request: request)
            }
            if request == generation && !Task.isCancelled { loadedKey = idOrUsername }
        } catch {
            guard request == generation, !Task.isCancelled else { return }
            let failure = error as? APIError
            if failure?.httpStatus == 404 || failure?.code == .notFound {
                profile = nil
                threads = []
                state = .notFound
            } else if profile == nil {
                state = .failed(failure?.message ?? tr("toast.networkError"))
            } else {
                postsFailed = true
            }
        }
    }

    func loadPosts(_ api: OnvoAPI) async {
        guard profile?.isLocked == false, let userId = profile?.id, !postsLoading, cursor != nil || postsFailed else { return }
        let request = generation
        postsLoading = true
        postsFailed = false
        defer { if request == generation { postsLoading = false } }
        await fetchPage(api, userId: userId, after: cursor, request: request)
    }

    private func fetchPage(_ api: OnvoAPI, userId: String, after: String?, request: Int) async {
        do {
            let page = try await api.posts.byUser(userId, cursor: after, limit: 20)
            guard request == generation else { return }
            let cards = ThreadAdapter.cards(from: page.items)
            if after == nil { threads = cards } else { threads.appendDeduplicated(cards) }
            cursor = page.hasMore && page.nextCursor != after ? page.nextCursor : nil
        } catch {
            if request == generation && !Task.isCancelled { postsFailed = true }
        }
    }

    func removeThread(_ id: String) { threads.removeAll { $0.id == id } }

    // Optimistic like / bookmark / repost come from `ThreadEngaging`.

    private(set) var updatingFollow = false

    func toggleFollow(_ model: AppModel) async {
        guard let p = profile, !updatingFollow, !p.isMuted, !p.isSelf else { return }
        updatingFollow = true
        defer { updatingFollow = false }
        do {
            let result = try await model.api.follow.setFollowing(!p.isFollowing && !p.followRequested, target: p.id)
            model.relationshipsChanged()
            guard var current = profile, current.id == p.id else { return }
            current.applyFollow(following: result.following, requested: result.requested == true)
            profile = current
            if current.isLocked { threads = [] }
            await load(model.api, idOrUsername: profileKey ?? p.id, currentUserId: model.status?.user.id)
        } catch {
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }

    func toggleMute(_ api: OnvoAPI) async {
        guard var p = profile else { return }
        let was = p.isMuted
        p.isMuted.toggle(); profile = p
        do {
            if was { try await api.users.unmute(userId: p.id) }
            else {
                try await api.users.mute(userId: p.id)
                if profile?.id == p.id {
                    profile?.applyFollow(following: false, requested: false)
                    threads = []
                }
            }
        } catch {
            if var cur = profile { cur.isMuted = was; profile = cur }
            ToastCenter.shared.error((error as? APIError)?.message ?? tr("toast.networkError"))
        }
    }
}
