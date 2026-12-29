import XCTest
@testable import OnvoPlay

final class InstalledGameTests: XCTestCase {
    private var folder: TemporaryFolder!

    override func setUpWithError() throws { folder = try TemporaryFolder() }

    private func files(_ files: [(String, String)]) throws -> InstalledGame {
        let content = try folder.file("content", Data(files.map(\.1).joined().utf8))
        return try InstalledGame(files.map { .init(path: $0.0, bytes: $0.1.utf8.count) }, in: ReadableFile(content))
    }

    private func body(_ answer: GameFileAnswer?) async throws -> String {
        let answer = try XCTUnwrap(answer)
        var data = Data()
        while data.count < answer.count { data += try await answer.chunk(after: data.count) }
        return String(decoding: data, as: UTF8.self)
    }

    private func ask(_ files: InstalledGame, _ url: String, range: String? = nil) throws -> GameFileAnswer? {
        try files.answer(to: XCTUnwrap(URL(string: url)), range: range)
    }

    func testOnlyListedFilesExist() async throws {
        let files = try files([("index.html", "<p>"), ("a b/é.png", "picture"), ("e\u{301}.txt", "two"), ("é.txt", "one"), ("none", "")])
        let picture = try await body(ask(files, "onvo-game://game/a%20b/%C3%A9.png?v=2#x"))
        XCTAssertEqual(picture, "picture")
        // Two spellings of one letter are two files, as on the server.
        let one = try await body(ask(files, "onvo-game://game/%C3%A9.txt")), two = try await body(ask(files, "onvo-game://game/e%CC%81.txt"))
        XCTAssertEqual([one, two], ["one", "two"])
        XCTAssertEqual(try ask(files, "onvo-game://game/none")?.count, 0)
        for url in ["onvo-game://game/", "onvo-game://game/INDEX.html", "onvo-game://game/../content", "onvo-game://game/%2E%2E/content",
                    "onvo-game://game//index.html", "onvo-game://game/index.html/", "onvo-game://other/index.html",
                    "onvo-game://game:1/index.html", "file:///index.html", "https://game/index.html", "onvo-game://game/%FF"] {
            XCTAssertNil(try ask(files, url), url)
        }
    }

    func testTheListMustCoverTheContent() throws {
        let content = try ReadableFile(folder.file("content", Data("abc".utf8)))
        XCTAssertThrowsError(try InstalledGame([.init(path: "index.html", bytes: 2)], in: content))
        XCTAssertThrowsError(try InstalledGame([.init(path: "index.html", bytes: 4)], in: content))
    }

    func testRanges() async throws {
        let files = try files([("index.html", "page"), ("song.mp3", "0123456789"), ("after", "secret")])
        for (range, status, expected, place) in [
            (nil, 200, "0123456789", nil), ("bytes=0-1", 206, "01", "bytes 0-1/10"), ("bytes=4-", 206, "456789", "bytes 4-9/10"),
            ("bytes=8-99", 206, "89", "bytes 8-9/10"), ("bytes=-3", 206, "789", "bytes 7-9/10"), ("bytes=-99", 206, "0123456789", "bytes 0-9/10"),
            ("Bytes=9-9", 206, "9", "bytes 9-9/10"), ("bytes=10-", 416, "", "bytes */10"), ("bytes=-0", 416, "", "bytes */10"),
            ("bytes=0-1,3-4", 200, "0123456789", nil), ("bytes=3-1", 200, "0123456789", nil), ("bytes=-", 200, "0123456789", nil),
            ("bytes=a-b", 200, "0123456789", nil), ("bytes=99999999999999999999-", 200, "0123456789", nil), ("lines=0-1", 200, "0123456789", nil),
        ] as [(String?, Int, String, String?)] {
            let answer = try XCTUnwrap(ask(files, "onvo-game://game/song.mp3", range: range)), name = range ?? "none"
            XCTAssertEqual(answer.status, status, name)
            XCTAssertEqual(answer.headers["Content-Range"], place, name)
            XCTAssertEqual(answer.headers["Content-Length"], String(expected.count), name)
            XCTAssertEqual(answer.headers["Content-Type"], "audio/mpeg")
            let text = try await body(answer)
            XCTAssertEqual(text, expected, name)
        }
    }

    func testTypes() {
        for (path, type) in [("a.JS", "text/javascript; charset=utf-8"), ("b/c.mjs", "text/javascript; charset=utf-8"), ("x.wasm", "application/wasm"),
                             ("f.woff2", "font/woff2"), ("a.b.png", "image/png"), ("data", "application/octet-stream"),
                             ("a.png/data", "application/octet-stream"), ("x.pck", "application/octet-stream"), ("x.", "application/octet-stream")] {
            XCTAssertEqual(MediaType.of(path: path), type, path)
        }
    }

    /// The system may empty Caches, or the person the store, while the game runs.
    func testFilesOutliveTheirDeletion() async throws {
        let long = String(repeating: "x", count: 1_300_000), files = try files([("index.html", long)])
        try FileManager.default.removeItem(at: folder.url)
        let text = try await body(ask(files, "onvo-game://game/index.html"))
        XCTAssertEqual(text, long)
    }
}
