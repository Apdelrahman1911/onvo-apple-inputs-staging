import Foundation

extension Array where Element: Identifiable {
    /// Append the elements whose `id` isn't already present — the merge step every
    /// cursor-paginated list performs when loading the next page.
    mutating func appendDeduplicated(_ newElements: [Element]) {
        var existing = Set(map(\.id))
        append(contentsOf: newElements.filter { existing.insert($0.id).inserted })
    }
}
