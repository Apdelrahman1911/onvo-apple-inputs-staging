import XCTest
@testable import OnvoPlay

final class GamePageTests: XCTestCase {
    /// A game and the document the browser player builds for it.
    private struct Sample: Decodable {
        let name: String
        let bundle: String
        let page: String
    }

    private let game = PlayGame(id: "moss", title: "Moss")

    /// scripts/play-resources.mjs records the script. The browser player no longer opens exports
    /// with their files inside, so that document is from the last version that did.
    func testPagesMatchTheBrowserPlayer() throws {
        for name in ["pages", "export-page"] {
            try assertSamplesMatch(XCTUnwrap(Bundle.module.url(forResource: "Vectors/\(name)", withExtension: "json")))
        }
    }

    /// Larger games recorded outside the repository. Set ONVO_PAGE_SAMPLES to their folder.
    func testRecordedGamesMatchTheBrowserPlayer() throws {
        guard let folder = ProcessInfo.processInfo.environment["ONVO_PAGE_SAMPLES"] else {
            throw XCTSkip("no recorded games")
        }
        try assertSamplesMatch(URL(fileURLWithPath: folder).appendingPathComponent("pages.json"))
    }

    private func assertSamplesMatch(_ file: URL) throws {
        let samples = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: file))
        XCTAssertFalse(samples.isEmpty)
        for sample in samples {
            let page = try GamePage(bundle: Data(sample.bundle.utf8), game: game, nonce: "NONCE").html
            let browser = Array(sample.page.utf8), native = Array(try withoutAdditions(page).utf8)
            let difference = zip(native, browser).enumerated().first { $1.0 != $1.1 }?.offset
            XCTAssertNil(difference, sample.name)
            XCTAssertEqual(native.count, browser.count, sample.name)
        }
    }

    /// Takes out what only a page of its own needs, and fails when any of it is missing.
    private func withoutAdditions(_ page: String) throws -> String {
        var page = page
        let isScript = page.contains("nonce-NONCE")
        let scale = isScript ? ", user-scalable=no" : ""
        for (addition, original) in [
            (", maximum-scale=1, user-scalable=no, viewport-fit=cover\">", "\(scale)\">"),
            ("<style>html{-webkit-text-size-adjust:100%;text-size-adjust:100%}</style>", ""),
            ("<script nonce=\"NONCE\">\(GamePage.viewportGuard)</script>", ""),
        ] {
            let range = try XCTUnwrap(page.range(of: addition))
            page.replaceSubrange(range, with: original)
        }
        return page
    }

    /// The copy in Resources is exact. This runs wherever the whole repository is checked out.
    func testTheBridgeFollowsTheWebSDK() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0 ..< 8 { root.deleteLastPathComponent() }
        let source = root.appendingPathComponent("packages/onvo/player/bridge.js")
        guard FileManager.default.fileExists(atPath: source.path) else { throw XCTSkip("no web SDK next to the package") }
        let url = try XCTUnwrap(Bundle.onvoPlay.url(forResource: "bridge", withExtension: "js"))
        let copy = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(try String(contentsOf: source, encoding: .utf8).contains(copy + "\n"),
                      "bridge.js has changed: run scripts/play-resources.mjs")
    }

    // MARK: Games with files

    private func page(files: [String: String]) throws -> GamePage {
        let folder = try TemporaryFolder()
        let url = folder.url.appendingPathComponent("content")
        let list = files.sorted { $0.key < $1.key }
        try Data(list.map(\.value).joined().utf8).write(to: url)
        let installed = try InstalledGame(list.map { .init(path: $0.key, bytes: $0.value.utf8.count) }, contentAt: url)
        return try GamePage(files: installed, game: game, nonce: "NONCE")
    }

    private func policy(of page: GamePage) throws -> [String: String] {
        let start = try XCTUnwrap(page.html.range(of: "Content-Security-Policy\" content=\"")).upperBound
        let text = page.html[start...].prefix { $0 != "\"" }
        return Dictionary(uniqueKeysWithValues: text.split(separator: ";").map { rule in
            let words = rule.split(separator: " ", maxSplits: 1)
            return (String(words[0]), String(words[1]))
        })
    }

    func testAWebsiteMayUseItsOwnFilesAndNothingElse() throws {
        let page = try page(files: ["index.html": "<p>Kingfisher</p>"])
        let rules = try policy(of: page)
        XCTAssertEqual(rules["default-src"], "'none'")
        XCTAssertEqual(rules["base-uri"], "onvo-game://game/")
        XCTAssertEqual(rules["form-action"], "'none'")
        XCTAssertEqual(rules["worker-src"], "blob:")
        for kind in ["connect-src", "img-src", "font-src", "media-src"] {
            XCTAssertEqual(rules[kind], "blob: data: onvo-game://game/", kind)
        }
        XCTAssertEqual(rules["script-src"], "'unsafe-inline' 'wasm-unsafe-eval' blob: data: onvo-game://game/")
        XCTAssertFalse(page.html.contains("Kingfisher"), "the page reads its files itself, so its size does not depend on them")
        // An address before the base would mean another folder in one of the two ways of loading.
        let base = try XCTUnwrap(page.html.range(of: "<base href=\"onvo-game://game/\">"))
        let start = try XCTUnwrap(page.html.range(of: "function start(run)"))
        XCTAssertLessThan(base.lowerBound, start.lowerBound)
        XCTAssertEqual(page.headers["Content-Security-Policy"], "sandbox allow-scripts")
    }

    func testAScriptWithFilesIsAsLockedAsOneInThePage() throws {
        let page = try page(files: ["game.js": "var OnvoGame;"])
        let old = try GamePage(bundle: Data("var OnvoGame;".utf8), game: game, nonce: "NONCE")
        XCTAssertEqual(try policy(of: page), try policy(of: old))
        XCTAssertTrue(page.html.contains("<script nonce=\"NONCE\" crossorigin src=\"onvo-game://game/game.js\"></script>"))
        XCTAssertFalse(page.html.contains("var OnvoGame;"))
        XCTAssertEqual(page.headers, old.headers)
    }

    func testHeadersIsolateTheGame() throws {
        var game = game
        let plain = try GamePage(bundle: Data("x".utf8), game: game).headers
        XCTAssertEqual(plain["Content-Security-Policy"], "sandbox allow-scripts")
        XCTAssertEqual(plain["Referrer-Policy"], "no-referrer")
        XCTAssertEqual(plain["X-Content-Type-Options"], "nosniff")
        XCTAssertEqual(plain["Cache-Control"], "no-store")
        game.pointerLock = true
        let locked = try GamePage(bundle: Data("x".utf8), game: game).headers
        XCTAssertEqual(locked["Content-Security-Policy"], "sandbox allow-scripts allow-pointer-lock")
    }

    func testEveryPageHasItsOwnNonce() throws {
        let first = try GamePage(bundle: Data("x".utf8), game: game).html
        let second = try GamePage(bundle: Data("x".utf8), game: game).html
        XCTAssertNotEqual(first, second)
    }

    func testByteOrderMarkAndBrokenTextDoNotStopAGame() throws {
        let marked = try GamePage(bundle: Data([0xEF, 0xBB, 0xBF] + "ONVO-HTML/1\n{}".utf8), game: game).html
        XCTAssertTrue(marked.contains("(JSON.parse(\"{}\"),"))
        XCTAssertTrue(try GamePage(bundle: Data([0xFF, 0x41]), game: game).html.contains("\u{FFFD}A"))
        XCTAssertThrowsError(try GamePage(bundle: Data(), game: game))
    }
}
