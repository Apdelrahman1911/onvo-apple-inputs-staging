import XCTest
@testable import OnvoPlay

final class PageLimitsTests: XCTestCase {
    func testCommandsPerSecond() {
        var limits = PageLimits()
        XCTAssertEqual((0 ..< 60).filter { _ in limits.takeCommand(5000) }.count, 48)
        XCTAssertFalse(limits.takeCommand(5999))
        XCTAssertTrue(limits.takeCommand(6000))
    }

    func testMotionBucketRefillsThirtyTimesASecond() {
        var limits = PageLimits()
        XCTAssertEqual((0 ..< 10).filter { _ in limits.takeMotion(1000) }.count, 4)
        XCTAssertFalse(limits.takeMotion(1030))
        XCTAssertTrue(limits.takeMotion(1034))
        // A 120 Hz renderer ends up with 30 a second, evenly spread.
        let frames = (1 ... 120).map { 10_000 + Double($0) * 1000 / 120 }
        let sent = frames.filter { limits.takeMotion($0) }
        XCTAssertEqual(Double(sent.count), 33, accuracy: 1)
        XCTAssertGreaterThan(sent.last!, 10_960)
    }

    func testPositionsAreSpaced() {
        var limits = PageLimits()
        XCTAssertEqual([0.0, 40, 79, 80, 159, 200].filter { limits.takePositions($0) }, [0, 80, 200])
    }

    func testStorageHasARateAndAFewSlots() {
        var limits = PageLimits()
        XCTAssertEqual((0 ..< 6).filter { _ in limits.beginStorage(0) }.count, 4)
        for _ in 0 ..< 4 { limits.endStorage() }
        var started = 0
        for _ in 0 ..< 10 where limits.beginStorage(500) { started += 1; limits.endStorage() }
        XCTAssertEqual(started, 6, "refused calls count as well")
        XCTAssertTrue(limits.beginStorage(1000))
    }
}
