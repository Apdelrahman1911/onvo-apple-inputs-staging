import XCTest
@testable import OnvoPlay

final class PageOutboxTests: XCTestCase {
    private static func read(_ outbox: PageOutbox, _ count: Int) async -> [String] {
        var seen: [String] = []
        for await message in outbox.messages() {
            seen.append(message)
            if seen.count == count { break }
        }
        return seen
    }

    func testAnAwakePageGetsEverythingInOrder() async {
        let outbox = PageOutbox()
        outbox.add(.view, "v1")
        outbox.add(.news, "e1")
        outbox.add(.view, "v2")
        outbox.add(.motion(from: "a", name: nil), "m1")
        outbox.add(.motion(from: "a", name: nil), "m2")
        let seen = await Self.read(outbox, 5)
        XCTAssertEqual(seen, ["v1", "e1", "v2", "m1", "m2"])
    }

    func testASleepingPageCatchesUp() async {
        let outbox = PageOutbox()
        outbox.add(.focus, "blur")
        outbox.add(.view, "v1")
        outbox.setSuspended(true)
        outbox.add(.motion(from: "a", name: nil), "a1")
        outbox.add(.news, "e1")
        outbox.add(.motion(from: "a", name: "car"), "a-car")
        outbox.add(.motion(from: "b", name: nil), "b1")
        outbox.add(.view, "v2")
        outbox.add(.answer, "ack")
        outbox.add(.motion(from: "a", name: nil), "a2")
        outbox.add(.setting("sound"), "sound")
        outbox.add(.news, "e2")
        outbox.add(.focus, "focus")
        outbox.setSuspended(false)
        let seen = await Self.read(outbox, 9)
        XCTAssertEqual(seen, ["v2", "sound", "e1", "ack", "e2", "a-car", "b1", "a2", "focus"])
    }

    func testOnlySoMuchIsHeldAndAnswersStay() async {
        let outbox = PageOutbox()
        outbox.setSuspended(true)
        outbox.add(.answer, "ack")
        let filler = String(repeating: "x", count: 1023)
        for index in 0 ..< 300 { outbox.add(.news, "\(index % 10)" + filler) }
        outbox.add(.view, "view")
        outbox.setSuspended(false)
        let seen = await Self.read(outbox, 258)
        XCTAssertEqual(seen.first, "view")
        XCTAssertEqual(seen[1], "ack")
        XCTAssertEqual(seen[2].first, "4", "the oldest 44 are gone")
        XCTAssertEqual(seen.last?.first, "9")
    }

    func testAPageThatKeepsAskingInItsSleepCannotFillTheMemory() async {
        let outbox = PageOutbox()
        outbox.setSuspended(true)
        outbox.add(.news, "news")
        for index in 0 ..< 10 { outbox.add(.answer, "\(index)" + String(repeating: "x", count: 100 * 1024)) }
        outbox.setSuspended(false)
        let seen = await Self.read(outbox, 3)
        XCTAssertEqual(seen.map { $0.prefix(1) }, ["n", "8", "9"])
    }

    func testNothingFromTheOldRoomOrPageArrives() async {
        let outbox = PageOutbox()
        outbox.setSuspended(true)
        outbox.add(.news, "old")
        outbox.add(.motion(from: "a", name: nil), "old")
        outbox.add(.answer, "ack")
        outbox.forgetRoom()
        outbox.setSuspended(false)
        var seen = await Self.read(outbox, 1)
        XCTAssertEqual(seen, ["ack"])
        outbox.add(.view, "old page")
        outbox.clear()
        outbox.add(.view, "new page")
        seen = await Self.read(outbox, 1)
        XCTAssertEqual(seen, ["new page"])
    }

    func testEndsForItsConsumer() async {
        let finished = PageOutbox()
        let reader = Task { await PageOutboxTests.read(finished, 10) }
        finished.add(.view, "v")
        finished.finish()
        _ = await reader.value

        let cancelled = PageOutbox()
        let waiting = Task { await PageOutboxTests.read(cancelled, 10) }
        waiting.cancel()
        let seen = await waiting.value
        XCTAssertEqual(seen, [])
    }

    /// Closing a game while a message arrives once made the two wait for each other for ever.
    func testClosingWhileAMessageArrivesNeverHangs() async {
        for _ in 0..<3000 {
            let outbox = PageOutbox()
            let page = Task { for await _ in outbox.messages() {} }
            async let news: Void = { outbox.add(.news, "e") }()
            async let end: Void = { page.cancel() }()
            _ = await (news, end)
            await page.value
        }
    }
}
