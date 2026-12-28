import Foundation
import Observation

/// Who saw and who liked the own story.
@MainActor @Observable
final class StoryActivityModel {
    enum List: String, CaseIterable, Identifiable {
        case viewers, likes
        var id: Self { self }
        /// The server sends no more than this.
        var most: Int { self == .viewers ? 500 : 100 }
    }

    let storyID: String
    private(set) var lists: [List: LoadState<[StoryViewer]>] = [:]
    @ObservationIgnored private let api: OnvoAPI
    @ObservationIgnored private let requests: StoryRequests

    init(storyID: String, api: OnvoAPI, requests: StoryRequests) {
        self.storyID = storyID
        self.api = api
        self.requests = requests
    }

    subscript(list: List) -> LoadState<[StoryViewer]> { lists[list] ?? .idle }

    func load(_ list: List, quietly: Bool = false) async {
        var state = self[list]
        state.begin()
        lists[list] = state
        let ask = { [api, storyID] in
            list == .viewers ? try await api.stories.viewers(storyId: storyID) : try await api.stories.likes(storyId: storyID)
        }
        let result: Result<[StoryViewer], any Error>
        do {
            result = .success(try await quietly ? requests.quiet(ask) : requests.tapped(ask))
        } catch {
            result = .failure(error)
        }
        // Another answer may have come in while this one was on its way.
        state = self[list]
        state.finish(result)
        lists[list] = state
    }

    /// People can look without being listed, so a list can be shorter than the number.
    func hidesSomebody(_ list: List, count: Int) -> Bool {
        guard let rows = self[list].value else { return false }
        return rows.count < min(count, list.most)
    }

    func isCut(_ list: List) -> Bool { (self[list].value?.count ?? 0) >= list.most }
}
