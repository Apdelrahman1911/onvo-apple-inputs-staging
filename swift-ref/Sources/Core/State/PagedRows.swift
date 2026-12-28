import Foundation

/// How rows of different pages come together.
enum PagedRows {
    static func unique<Item: Identifiable>(_ rows: [Item]) -> [Item] {
        new(rows, notIn: [])
    }

    static func new<Item: Identifiable>(_ rows: [Item], notIn old: [Item]) -> [Item] {
        var seen = Set(old.map(\.id))
        return rows.filter { seen.insert($0.id).inserted }
    }

    /// A fresh first page, followed by the rows below it that were loaded before.
    ///
    /// The two fit together when they share a row. Without one, too much is new in between
    /// and the list starts over with the fresh page. `next` is where the old rows ended.
    static func join<Item: Identifiable>(_ page: ListPage<Item>, to old: [Item], keepingRest: Bool, next: PagePosition?,
                                         edits: PagedEdits<Item>, since start: Int) -> ListPage<Item> {
        // Added here, and not known to the server yet when it answered.
        func isLocal(_ row: Item) -> Bool { edits.isInserted(row.id, since: start) }

        let fresh = unique(edits.applied(to: page.items, since: start))
        let places = Dictionary(old.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let anchor = fresh.reversed().lazy.compactMap { places[$0.id] }.first

        let top = new(old.prefix(anchor ?? old.count).filter(isLocal), notIn: fresh) + fresh
        var below = new(old.suffix(from: anchor.map { $0 + 1 } ?? old.count).map { $0 }, notIn: top)
        // Without a following page the fresh one is the whole list, and other rows are gone.
        if !keepingRest || page.next == nil { below = below.filter(isLocal) }

        let kept = below.filter { !isLocal($0) }.count
        guard kept > 0 else { return ListPage(items: top + below, next: page.next) }
        guard case .offset = next else { return ListPage(items: top + below, next: next) }
        // Starting too early only repeats rows, which are dropped. Too late would skip some.
        return ListPage(items: top + below, next: .offset(fresh.count + kept))
    }
}
