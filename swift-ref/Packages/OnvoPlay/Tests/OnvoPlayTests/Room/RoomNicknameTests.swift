import XCTest
@testable import OnvoPlay

/// The rules of `present` in apps/api/src/modules/play/rooms.ts.
final class RoomNicknameTests: XCTestCase {
    func testNamesThatAreAllowed() {
        for (typed, kept) in [
            ("Mira", "Mira"), ("  Mira   K  ", "Mira K"), ("ميرا", "ميرا"), ("7", "7"), ("🎮", "🎮"), ("e\u{301}", "\u{e9}"),
            (String(repeating: "a", count: 24), String(repeating: "a", count: 24)),
        ] {
            XCTAssertEqual(RoomNickname.cleaned(typed).map { Array($0.unicodeScalars) }, Array(kept.unicodeScalars), typed)
        }
    }

    func testNamesThatAreNot() {
        for typed in ["", "   ", "@mira", "a\nb", "a\u{200B}b", "a\u{202E}b", "a\u{2028}b", "***", "#", String(repeating: "a", count: 25),
                      // JavaScript counts UTF-16.
                      String(repeating: "🎮", count: 13)] {
            XCTAssertNil(RoomNickname.cleaned(typed), typed)
        }
    }
}
