import XCTest
@testable import OnvoPlay

final class RoomFeedTests: XCTestCase {
    private func event(_ number: Int) -> RoomEvent { .event(from: "a", name: "play", data: RawJSON(number), isPrivate: false) }
    private func signal(_ number: Int) -> RoomEvent { .signal(from: "a", name: "pose", data: RawJSON(number)) }

    func testASlowReaderLosesSignalsOnly() async {
        let feed = RoomFeed()
        let all = (0..<RoomFeed.maxWaiting).map(signal)
        all.forEach(feed.send)
        feed.send(event(1))
        feed.send(signal(-1))
        feed.send(event(2))
        feed.finish()
        feed.send(event(3))
        let events = await collect(feed.stream())
        XCTAssertEqual(events, all + [event(1), event(2)])
    }

    func testKeepsTheOrderWhileBothSidesAreBusy() async {
        let feed = RoomFeed()
        let stream = feed.stream()
        let reading = Task { await collect(stream) }
        for number in 0..<5000 {
            feed.send(event(number))
            if number % 7 == 0 { await Task.yield() }
        }
        feed.finish()
        let events = await reading.value
        XCTAssertEqual(events, (0..<5000).map(event))
    }

    func testAReaderThatStopsIsReleased() async {
        let feed = RoomFeed()
        let stream = feed.stream()
        let reading = Task { await collect(stream) }
        feed.send(event(1))
        await settle()
        reading.cancel()
        let events = await reading.value
        XCTAssertEqual(events, [event(1)])
        feed.send(event(2))
        let rest = await collect(feed.stream())
        XCTAssertEqual(rest, [], "Nothing is kept for a reader that is gone")
    }
}

private func collect(_ stream: AsyncStream<RoomEvent>) async -> [RoomEvent] {
    var events: [RoomEvent] = []
    for await event in stream { events.append(event) }
    return events
}
