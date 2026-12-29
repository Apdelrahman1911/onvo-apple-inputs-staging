import XCTest
@testable import OnvoPlay

final class SignalPacerTests: XCTestCase {
    private func item(_ name: String, _ value: Int = 0, compact: Bool = true, scope: String? = nil) -> SignalPacer.Item {
        SignalPacer.Item(name: name, data: RawJSON(value), scope: scope, isCompact: compact)
    }

    func testMovementFollowsTheRateOfTheRoom() {
        var pacer = SignalPacer()
        var sent = 0
        // A 120 Hz renderer in a room with 30 updates a second, over two seconds.
        for frame in 0..<240 {
            let now = Duration.microseconds(frame * 8333)
            if case .send = pacer.offer(item("move", frame), now: now, rate: 30) { sent += 1 }
            if pacer.wait != nil, pacer.next(now: now, rate: 30) != nil { sent += 1 }
        }
        XCTAssertEqual(sent, 60, accuracy: 2)
    }

    func testTheLatestValueWaitsAndKeepsItsPlace() {
        var pacer = SignalPacer()
        XCTAssertEqual(pacer.offer(item("a", 1), now: .zero, rate: 10), .send(item("a", 1)))
        XCTAssertEqual(pacer.offer(item("a", 2), now: .zero, rate: 10), .queued)
        XCTAssertEqual(pacer.wait, .milliseconds(100))
        XCTAssertEqual(pacer.offer(item("b", 1), now: .zero, rate: 10), .queued)
        XCTAssertEqual(pacer.offer(item("a", 3), now: .zero, rate: 10), .queued)
        XCTAssertEqual(pacer.next(now: .milliseconds(100), rate: 10), item("a", 3))
        XCTAssertEqual(pacer.wait, .milliseconds(100))
        XCTAssertEqual(pacer.next(now: .milliseconds(200), rate: 10), item("b", 1))
        XCTAssertNil(pacer.wait)
    }

    func testFourStreamsMayWait() {
        var pacer = SignalPacer()
        _ = pacer.offer(item("first"), now: .zero, rate: 10)
        for name in ["a", "b", "c"] { XCTAssertEqual(pacer.offer(item(name), now: .zero, rate: 10), .queued) }
        XCTAssertEqual(pacer.offer(item("a", scope: "group"), now: .zero, rate: 10), .queued, "A group stream is a stream of its own")
        XCTAssertEqual(pacer.offer(item("d"), now: .zero, rate: 10), .dropped)
        XCTAssertEqual(pacer.offer(item("c", 9), now: .zero, rate: 10), .queued)
    }

    func testPlainSignalsMayComeInBursts() {
        var pacer = SignalPacer()
        for number in 0..<30 { XCTAssertEqual(pacer.offer(item("s", number, compact: false), now: .zero, rate: 15), .send(item("s", number, compact: false))) }
        XCTAssertEqual(pacer.offer(item("s", 31, compact: false), now: .zero, rate: 15), .queued)
        XCTAssertEqual(pacer.wait, .milliseconds(34), "One raw credit comes back every thirtieth of a second")
        XCTAssertNil(pacer.next(now: .milliseconds(10), rate: 15))
        XCTAssertEqual(pacer.next(now: .milliseconds(34), rate: 15), item("s", 31, compact: false))
    }

    func testAnIdleStreamSavesUpOneUpdateOnly() {
        var pacer = SignalPacer()
        _ = pacer.offer(item("a", 0), now: .zero, rate: 10)
        let later = Duration.seconds(10)
        XCTAssertEqual(pacer.offer(item("a", 1), now: later, rate: 10), .send(item("a", 1)))
        XCTAssertEqual(pacer.offer(item("a", 2), now: later, rate: 10), .send(item("a", 2)))
        XCTAssertEqual(pacer.offer(item("a", 3), now: later, rate: 10), .queued)
    }
}
