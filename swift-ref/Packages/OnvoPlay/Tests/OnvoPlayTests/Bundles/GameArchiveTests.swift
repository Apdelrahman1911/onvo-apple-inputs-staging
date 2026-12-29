import XCTest
@testable import OnvoPlay

final class GameArchiveTests: XCTestCase {
    private let decoder = JSONDecoder()

    /// The server computes the digest over its own JSON, and the app over a description that it
    /// has taken apart and put together again.
    func testDigestsMatchTheServer() throws {
        let vector = try ArchiveVector()
        XCTAssertEqual(try vector.archive.digest, vector.digest)
        let odd = try decoder.decode(GameArchive.self, from: vector.oddDescription)
        XCTAssertEqual(odd.digest, vector.oddDigest)
        XCTAssertNoThrow(try odd.validate(), "two spellings of é are two files")
        XCTAssertEqual(SHA256Digest.hex(vector.oddDescription), vector.oddDigest)
    }

    /// The app's decoder turns `file_id` into `fileId` before anybody sees it.
    func testBothKindsOfDecoder() throws {
        let vector = try ArchiveVector(), converting = JSONDecoder()
        converting.keyDecodingStrategy = .convertFromSnakeCase
        XCTAssertEqual(try converting.decode(GameArchive.self, from: vector.description), try vector.archive)
    }

    func testFileRules() {
        func isValid(_ files: [(String, Int)]) -> Bool {
            (try? GameArchive.validate(files.map { GameArchive.File(path: $0.0, bytes: $0.1) })) != nil
        }
        XCTAssertTrue(isValid([("index.html", 1), ("a/b c/é.png", 0)]))
        XCTAssertTrue(isValid([("game.js", 512 << 20)]))
        XCTAssertFalse(isValid([]))
        XCTAssertFalse(isValid([("index.html", 0)]))
        XCTAssertFalse(isValid([("main.html", 1)]))
        XCTAssertFalse(isValid([("game.js", 1), ("a.png", 1)]))
        XCTAssertFalse(isValid([("index.html", 1), ("index.html", 1)]))
        XCTAssertFalse(isValid([("index.html", 1), ("a", 512 << 20)]))
        XCTAssertFalse(isValid([("index.html", 1), ("a", -1)]))
        XCTAssertFalse(isValid([("index.html", 1), ("a", .max), ("b", .max)]))
        XCTAssertFalse(isValid([("index.html", 1)] + (0 ..< 2048).map { ("\($0)", 1) }))
        for path in ["", "/a", "a/", "a//b", ".", "..", "../a", "a/../b", "a/./b", "a\\b", "a?b", "a#b", "a%b", "a:b", "a\u{0}", "a\nb",
                     "a/\u{301}/../b", String(repeating: "a", count: 257)] {
            XCTAssertFalse(isValid([("index.html", 1), (path, 1)]), path)
        }
        // A combining mark makes a slash part of another character in Swift.
        XCTAssertFalse(isValid([("index.html", 1), ("a/\u{301}/..", 1)]))
        XCTAssertTrue(isValid([("index.html", 1), (String(repeating: "é", count: 256), 1)]))
    }

    func testDescriptionRules() throws {
        let good = try ArchiveVector().archive
        XCTAssertNoThrow(try good.validate())
        func with(size: Int? = nil, sha256: String? = nil, key: String? = nil) -> GameArchive {
            GameArchive(url: good.url, fileID: good.fileID, size: size ?? good.size, sha256: sha256 ?? good.sha256, key: key ?? good.key,
                        files: good.files)
        }
        for bad in [with(size: good.plainBytes), with(size: good.plainBytes + 1025), with(size: -1), with(sha256: "x"),
                    with(sha256: good.sha256.uppercased()), with(key: String(good.key.dropLast())), with(key: "")] {
            assertPlayError("wrong_release") { try bad.validate() }
        }
    }
}
