import XCTest
@testable import OnvoPlay

final class BundleStoreTests: XCTestCase {
    private var server: HTTPFixture!
    private var directory: URL!
    private static let sizeLimit = 1 << 20
    private let bundle = Data("var OnvoGame = {}; // é".utf8)

    override func setUpWithError() throws {
        server = try HTTPFixture()
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        server.stop()
        try? FileManager.default.removeItem(at: directory)
    }

    private func store(capacity: Int = 1 << 20, patience: TimeInterval = 10,
                       now: @escaping @Sendable () -> Date = { Date() }) -> BundleStore {
        BundleStore(directory: directory, capacity: capacity, web: server.url,
                    limits: .init(bundle: Self.sizeLimit, patience: patience), now: now, freeBytes: { nil })
    }

    private func game(_ data: Data, id: String = "moss") -> PlayGame {
        PlayGame(id: id, version: 3, sha256: SHA256Digest.hex(data), pageURL: server.url.appendingPathComponent("edge/moss"), title: "Moss")
    }

    private func assertFails(_ code: String, _ work: () async throws -> Void, line: UInt = #line) async {
        do {
            try await work()
            XCTFail("expected \(code)", line: line)
        } catch {
            XCTAssertEqual((error as? PlayError)?.code, code, line: line)
        }
    }

    private let edge = "/edge/moss/game.txt"
    private let site = "/game/moss/game.js"

    /// Requests for bundles. Each place is asked for a description first.
    private var bundleRequests: [String] {
        server.requests.map(\.target).filter { !$0.contains("/game.json") }
    }

    // MARK: Sources

    func testDigests() {
        XCTAssertEqual(SHA256Digest.hex(Data()), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertEqual(SHA256Digest.hex(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)),
                       "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
        XCTAssertEqual(SHA256Digest.hex(Data(repeating: 0x61, count: 1_000_000)),
                       "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    }

    func testAddresses() {
        let digest = SHA256Digest.hex(bundle)
        func edge(_ page: String) -> String? { BundleSource.edge(page: URL(string: page)!, digest: digest)?.bundle.absoluteString }
        XCTAssertEqual(edge("https://a.example/g/moss/"), "https://a.example/g/moss/game.txt?digest=\(digest)")
        XCTAssertEqual(edge("https://a.example"), "https://a.example/game.txt?digest=\(digest)")
        for page in ["http://a.example/g", "https://u:p@a.example/g", "https://a.example/g?x=1", "https://a.example/g#x", "file:///g"] {
            XCTAssertNil(edge(page), page)
        }
        XCTAssertEqual(BundleSource.edge(page: URL(string: "https://a.example/g/moss/")!, digest: digest)?.archive.absoluteString,
                       "https://a.example/g/moss/game.json?digest=\(digest)")
        let odd = PlayGame(id: "a/../b?", title: "")
        let site = BundleSource.site(game: odd, web: URL(string: "https://onvo.example")!)
        XCTAssertEqual(site?.archive.absoluteString, "https://onvo.example/game/a%2F..%2Fb%3F/game.json")
        XCTAssertEqual(site?.bundle.absoluteString, "https://onvo.example/game/a%2F..%2Fb%3F/game.js")
    }

    func testEdgeComesFirstAndIsAskedOnce() async throws {
        let bundle = bundle, game = game(bundle)
        server.on(edge) { _, client in client.ok(bundle) }
        let store = store()
        let before = await store.contains(game)
        XCTAssertFalse(before)
        let first = try await store.bundle(for: game)
        let second = try await store.bundle(for: game)
        XCTAssertEqual(first, bundle)
        XCTAssertEqual(second, bundle)
        XCTAssertEqual(server.requests.map(\.target), ["/edge/moss/game.json", edge].map { "\($0)?digest=\(game.sha256!)" })
        XCTAssertFalse(server.requests[0].headers.contains("cookie:"))
        XCTAssertFalse(server.requests[0].headers.contains("authorization:"))
        let after = await store.contains(game), usage = await store.usage()
        XCTAssertTrue(after)
        XCTAssertEqual(usage, bundle.count)
    }

    func testAnOlderGameCanBeMeasuredAndRemoved() async throws {
        let bundle = bundle, game = game(bundle), store = store()
        server.on(edge) { _, client in client.ok(bundle) }
        _ = try await store.bundle(for: game)
        let size = await store.size(of: game), removed = await store.remove(game), after = await store.size(of: game)
        XCTAssertEqual(size, bundle.count)
        XCTAssertTrue(removed)
        XCTAssertNil(after)
        // Without a digest nothing is ever on the disk, and a digest that is none names no file.
        for digest in [nil, "../../x"] {
            var odd = game
            odd.sha256 = digest
            let size = await store.size(of: odd), removed = await store.remove(odd)
            XCTAssertNil(size)
            XCTAssertTrue(removed)
        }
    }

    func testSiteAnswersWhenTheEdgeCannot() async throws {
        let bundle = bundle, home = server.url
        let broken: [(String, HTTPFixture.Answer)] = [
            ("wrong bytes", { _, client in client.ok(Data("other".utf8)) }),
            ("redirect", { _, client in client.head("302 Found", ["Location": "\(home)/elsewhere", "Content-Length": "0"]) }),
            ("truncated", { _, client in
                client.head("200 OK", ["Content-Length": String(bundle.count)])
                client.write(bundle.prefix(5))
            }),
            ("down", { _, client in client.head("503 Service Unavailable", ["Content-Length": "0"]) }),
        ]
        server.on("/elsewhere") { _, client in client.ok(bundle) }
        server.on(site) { _, client in client.ok(bundle) }
        for (name, answer) in broken {
            server.on(edge, answer)
            let store = store()
            let data = try await store.bundle(for: game(bundle))
            XCTAssertEqual(data, bundle, name)
            await store.clear()
        }
        XCTAssertFalse(server.requests.contains { $0.target == "/elsewhere" })
        XCTAssertEqual(bundleRequests.filter { $0.hasPrefix(site) }.count, broken.count)
    }

    func testRefusals() async throws {
        let game = game(bundle)
        await assertFails("missing") { _ = try await self.store().bundle(for: game) }
        server.on(site) { _, client in client.ok(Data("other".utf8)) }
        await assertFails("wrong_release") { _ = try await self.store().bundle(for: game) }
        server.on(site) { _, client in client.head("500 Oops", ["Content-Length": "0"]) }
        await assertFails("unavailable") { _ = try await self.store().bundle(for: game) }
        server.on(site) { _, client in client.head("200 OK", ["Content-Length": String(Self.sizeLimit + 1)]) }
        await assertFails("too_large") { _ = try await self.store().bundle(for: game) }
        // Without a length the limit holds while the bytes arrive.
        let chunk = Data(repeating: 0x20, count: 1 << 18)
        server.on(site) { _, client in
            client.head("200 OK", [:])
            for _ in 0 ..< 5 { client.write(chunk) }
        }
        await assertFails("too_large") { _ = try await self.store().bundle(for: game) }
        let kept = await store().usage()
        XCTAssertEqual(kept, 0)
    }

    func testSilenceEndsADownloadButASlowOneMayFinish() async throws {
        let bundle = bundle, game = game(bundle)
        server.on(site) { _, client in
            client.head("200 OK", ["Content-Length": String(bundle.count)])
            for byte in bundle {
                Thread.sleep(forTimeInterval: 0.06)
                client.write(Data([byte]))
            }
        }
        let data = try await store(patience: 1).bundle(for: game)
        XCTAssertEqual(data, bundle)
        await store().clear()

        let release = DispatchSemaphore(value: 0)
        server.on(site) { _, client in
            client.head("200 OK", ["Content-Length": String(bundle.count)])
            client.write(bundle.prefix(3))
            _ = release.wait(timeout: .now() + 8)
        }
        await assertFails("timeout") { _ = try await self.store(patience: 1).bundle(for: game) }
        release.signal()
    }

    func testNoServerIsOffline() async throws {
        let gone = try HTTPFixture()
        gone.stop()
        let store = BundleStore(directory: directory, capacity: 1, web: gone.url)
        await assertFails("offline") { _ = try await store.bundle(for: PlayGame(id: "moss", title: "")) }
    }

    // MARK: Sharing one download

    func testCallersShareADownloadAndOneMayGiveUp() async throws {
        let bundle = bundle, game = game(bundle), store = store()
        let started = expectation(description: "started"), release = DispatchSemaphore(value: 0)
        server.on(edge) { _, client in
            client.head("200 OK", ["Content-Length": String(bundle.count)])
            client.write(bundle.prefix(8))
            started.fulfill()
            _ = release.wait(timeout: .now() + 8)
            client.write(bundle.dropFirst(8))
        }
        let first = Task { try await store.bundle(for: game) }
        await fulfillment(of: [started], timeout: 8)
        let fractions = Recorder<Double>()
        let joined = expectation(description: "joined")
        joined.assertForOverFulfill = false
        let second = Task {
            try await store.bundle(for: game) {
                fractions.append($0)
                joined.fulfill()
            }
        }
        await fulfillment(of: [joined], timeout: 8)
        first.cancel()
        await assertFails("cancelled") { _ = try await first.value }
        release.signal()
        let data = try await second.value
        XCTAssertEqual(data, bundle)
        XCTAssertEqual(bundleRequests.count, 1)
        XCTAssertEqual(fractions.values, fractions.values.sorted())
        XCTAssertEqual(try XCTUnwrap(fractions.values.first), 8 / Double(bundle.count), accuracy: 0.001)
    }

    func testTheLastCallerStopsTheDownload() async throws {
        let store = store(), game = game(bundle)
        let started = expectation(description: "started"), ended = expectation(description: "ended")
        server.on(edge) { _, client in
            client.head("200 OK", [:])
            started.fulfill()
            while client.write(Data([0x20])) { Thread.sleep(forTimeInterval: 0.01) }
            ended.fulfill()
        }
        let only = Task { try await store.bundle(for: game) }
        await fulfillment(of: [started], timeout: 8)
        only.cancel()
        await assertFails("cancelled") { _ = try await only.value }
        await fulfillment(of: [ended], timeout: 8)
        // The site is not tried for somebody who left.
        XCTAssertEqual(bundleRequests.count, 1)

        let bundle = bundle
        server.on(edge) { _, client in client.ok(bundle) }
        let again = try await store.bundle(for: game)
        XCTAssertEqual(again, bundle)
    }

    // MARK: Disk

    func testDamagedFileIsFetchedAgain() async throws {
        let bundle = bundle, game = game(bundle)
        server.on(edge) { _, client in client.ok(bundle) }
        _ = try await store().bundle(for: game)
        let file = try XCTUnwrap(FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).first)
        try Data("damaged".utf8).write(to: file)
        let data = try await store().bundle(for: game)
        XCTAssertEqual(data, bundle)
        XCTAssertEqual(bundleRequests.count, 2)
    }

    func testLeastRecentlyPlayedGoesFirst() async throws {
        let clock = Recorder<Void>()
        let store = store(capacity: 250) { clock.append(()); return Date(timeIntervalSince1970: Double(clock.values.count) * 10) }
        let bundles = (0 ..< 3).map { Data(repeating: UInt8($0), count: 100) }
        let games = bundles.map { game($0) }
        try await store.store(bundles[0], for: games[0])
        try await store.store(bundles[1], for: games[1])
        _ = try await store.bundle(for: games[0])
        try await store.store(bundles[2], for: games[2])
        var kept: [Bool] = []
        for game in games { kept.append(await store.contains(game)) }
        XCTAssertEqual(kept, [true, false, true])

        // A bundle larger than the whole store still stays for the run that asked for it.
        let large = Data(repeating: 9, count: 400)
        try await store.store(large, for: game(large))
        let usage = await store.usage()
        XCTAssertEqual(usage, 400)
        await store.clear()
        let empty = await store.usage()
        XCTAssertEqual(empty, 0)
    }

    func testAWrongDigestNeverNamesAFile() async throws {
        let outside = directory.appendingPathComponent("outside.bundle")
        try FileManager.default.createDirectory(at: directory.appendingPathComponent("store"), withIntermediateDirectories: true)
        try bundle.write(to: outside)
        let store = BundleStore(directory: directory.appendingPathComponent("store"), capacity: 1000, web: server.url)
        let game = PlayGame(id: "moss", sha256: "../outside", title: "Moss")
        await assertFails("wrong_release") { _ = try await store.bundle(for: game) }
        let contains = await store.contains(game)
        XCTAssertFalse(contains)
        await store.prefetch(game)
        XCTAssertTrue(server.requests.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))
    }

    func testAHalfWrittenFileIsClearedAway() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(count: 100).write(to: directory.appendingPathComponent(".\(UUID().uuidString).draft"))
        try await store().store(bundle, for: game(bundle))
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        XCTAssertEqual(names, [SHA256Digest.hex(bundle) + ".bundle"])
    }

    func testStoredBundleMustMatchItsDigest() async throws {
        let store = store(), game = game(bundle)
        await assertFails("wrong_release") { try await store.store(Data("other".utf8), for: game) }
        await assertFails("too_large") {
            try await store.store(Data(count: Self.sizeLimit + 1), for: PlayGame(id: "moss", title: ""))
        }
    }

    func testGameWithoutDigestStaysOffTheDisk() async throws {
        let bundle = bundle, store = store()
        let link = PlayGame(id: "link_1", title: "Draft", isPreview: true)
        try await store.store(bundle, for: link)
        let remembered = try await store.bundle(for: link)
        XCTAssertEqual(remembered, bundle)
        XCTAssertTrue(server.requests.isEmpty)

        server.on(site) { _, client in client.ok(bundle) }
        for _ in 0 ..< 2 { _ = try await store.bundle(for: PlayGame(id: "moss", title: "Moss")) }
        XCTAssertEqual(server.requests.map(\.target), [site, site], "without a digest a description proves nothing")
        let usage = await store.usage()
        XCTAssertEqual(usage, 0)
    }

    func testPrefetchFillsTheStoreAndHidesFailures() async throws {
        let bundle = bundle, store = store(), game = game(bundle)
        await store.prefetch(game)
        var stored = await store.contains(game)
        XCTAssertFalse(stored)
        server.on(site) { _, client in client.ok(bundle) }
        await store.prefetch(game)
        stored = await store.contains(game)
        XCTAssertTrue(stored)
    }
}

private extension BundleStore {
    /// These tests are about games of the older kind.
    func bundle(for game: PlayGame, progress: (@Sendable (Double) -> Void)? = nil) async throws -> Data {
        guard case .bundle(let data) = try await content(for: game, progress: progress) else { throw PlayError("not_a_bundle") }
        return data
    }
}

/// Collects values from any thread.
final class Recorder<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [Value] = []

    func append(_ value: Value) { lock.withLock { stored.append(value) } }
    var values: [Value] { lock.withLock { stored } }
}
