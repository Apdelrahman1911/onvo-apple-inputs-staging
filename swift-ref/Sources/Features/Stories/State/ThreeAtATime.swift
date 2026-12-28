/// Works through a list with three running at once: more would fill the memory of a phone and the
/// line of a slow network.
/// - Parameter work: false when nothing new should start. What is running goes on to its end.
@MainActor
func threeAtATime<Item: Sendable>(_ items: [Item], _ work: @escaping @MainActor (Item) async -> Bool) async {
    var waiting = items[...]
    await withTaskGroup(of: Bool.self) { group in
        for _ in 0..<3 {
            if let item = waiting.popFirst() { group.addTask { await work(item) } }
        }
        var goesOn = true
        while let isFine = await group.next() {
            goesOn = goesOn && isFine
            if goesOn, let item = waiting.popFirst() { group.addTask { await work(item) } }
        }
    }
}
