import XCTest
@testable import OnvoPlay

final class VoiceLevelTests: XCTestCase {
    func testAQuietRoomIsStill() {
        var level = VoiceLevel()
        level.hear(0.009)
        XCTAssertEqual(level.value, 0)
    }

    func testItRisesAtOnceAndFallsSlowly() {
        var level = VoiceLevel()
        level.hear(0.5)
        XCTAssertEqual(level.value, 1)
        let fall = (0..<5).map { _ in level.hear(0); return level.value }
        XCTAssertEqual(fall, [0.75, 0.5, 0.25, 0, 0])
    }

    func testLouderIsHigher() {
        let values = [0.012, 0.025, 0.06, 0.14].map { energy in
            var level = VoiceLevel()
            level.hear(energy)
            return level.value
        }
        XCTAssertEqual(values, values.sorted())
        XCTAssertEqual(Set(values).count, 4)
    }
}
