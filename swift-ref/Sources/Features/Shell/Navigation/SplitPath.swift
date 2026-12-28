import Foundation

// One path for every width. Side by side, its beginning belongs to the list and the rest to the
// page next to it. Where there is only room for one, the same path is a plain stack.

extension Route {
    /// Another list of the same tab. It takes the place of the list and not of the page beside it.
    var isList: Bool {
        if case .inboxShelf = self { true } else { isOverPage }
    }

    /// A list that lies on a page of its own, which is no list: the way back leaves both sides.
    var isOverPage: Bool { self == .projects || self == .buildChats }

    /// The same page, whatever else a link asked for there.
    var page: Route {
        if case .project(let target) = self { .project(ProjectTarget(id: target.id)) } else { self }
    }
}

extension AppRouter.Stack {
    /// What lies on the list.
    var list: [Route] { Array(path.prefix(while: \.isList)) }

    /// The page beside the list, and everything on top of it.
    var detail: [Route] { Array(path.drop(while: \.isList)) }

    func openList(_ route: Route) {
        guard list.last != route else { return }
        path = list + [route] + detail
    }

    func show(_ route: Route) {
        let next = list + [route]
        if path != next { path = next }
    }

    /// The list moved by itself: somebody went back in it, or followed a link of a row.
    func listMoved(to new: [Route]) {
        let lists = Array(new.prefix(while: \.isList)), chosen = new.dropFirst(lists.count)
        let hasLeft = lists.isEmpty && list.contains(where: \.isOverPage)
        let next = lists + (chosen.isEmpty ? hasLeft ? [] : detail : Array(chosen))
        if path != next { path = next }
    }

    /// The same for what lies on the page beside it.
    func detailMoved(to above: [Route]) {
        let next = list + Array(detail.prefix(1)) + above
        if !detail.isEmpty, path != next { path = next }
    }
}

/// Whether a window has room for a list and a page, and how much each of them gets.
struct SplitWidths: Equatable {
    let list: CGFloat
    /// The page is as narrow as on a phone.
    let isPageNarrow: Bool

    /// Nil where one of them needs the whole window.
    init?(window: CGFloat, hasLargeText: Bool) {
        guard window >= (hasLargeText ? 980 : 700) else { return nil }
        list = min(max((window * 0.36).rounded(), 320), hasLargeText ? 460 : 400)
        isPageNarrow = window - list < 600
    }
}
