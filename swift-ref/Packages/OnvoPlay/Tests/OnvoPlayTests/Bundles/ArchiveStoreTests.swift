import XCTest
@testable import OnvoPlay

/// Games that come as a description and an archive on the CDN.
final class ArchiveStoreTests: XCTestCase {
    private var server: HTTPFixture!
    private var folder: TemporaryFolder!
    private var directory: URL { folder.url.appendingPathComponent("Games") }

    override func setUpWithError() throws {
        server = try HTTPFixture()
        folder = try TemporaryFolder()
    }

    override func tearDown() {
        server.stop()
        folder = nil
    }

    private func store(capacity: Int = 1 << 30, limits: GameDownload.Limits = .init(), free: Int? = nil,
                       now: @escaping @Sendable () -> Date = { Date() }) -> BundleStore {
        BundleStore(directory: directory, capacity: capacity, web: server.url, limits: limits, now: now, freeBytes: { free })
    }

    /// A game and everything a server has about it.
    private struct Sample {
        let game: PlayGame
        let archive: GameArchive
        let zip: Data
        let files: [(path: String, data: Data)]
        var cdn: String { "/cdn/\(game.id).zip" }
    }

    private func sample(_ id: String = "moss", text: String = "one", size: Int = 100) throws -> Sample {
        let files = [("index.html", Data("<p>\(text)</p>".utf8)), ("a/b.bin", Data((0 ..< size).map { UInt8(truncatingIfNeeded: $0) }))]
        let sources = try files.enumerated().map { PackedGame.Source(path: $1.0, file: try folder.file("source\($0)", $1.1)) }
        let zip = try folder.file("game.zip")
        let packed = try PackedGame.pack(sources, to: zip, key: SHA256Digest.hex(Data(id.utf8)), salt: Array(0 ..< 16))
        let archive = GameArchive(url: server.url.appendingPathComponent("cdn/\(id).zip").absoluteString, fileID: "f", size: packed.size,
                                  sha256: packed.sha256, key: packed.key, files: packed.files)
        let game = PlayGame(id: id, version: 3, sha256: archive.digest, pageURL: server.url.appendingPathComponent("edge/\(id)"), title: id)
        return try Sample(game: game, archive: archive, zip: Data(contentsOf: zip), files: files)
    }

    private func publish(_ sample: Sample, at place: String = "/edge/moss/game.json") {
        server.on(place) { _, client in client.ok(sample.archive.canonicalJSON) }
        server.on(sample.cdn) { _, client in client.ok(sample.zip) }
    }

    private func assertHas(_ content: GameContent?, _ sample: Sample, line: UInt = #line) async throws {
        guard case .files(let files) = content else { return XCTFail("no files", line: line) }
        for (path, data) in sample.files {
            let answer = try XCTUnwrap(files.answer(to: XCTUnwrap(URL(string: "onvo-game://game/" + path))), path, line: line)
            var read = Data()
            while read.count < answer.count { read += try await answer.chunk(after: read.count) }
            XCTAssertEqual(read, data, path, line: line)
        }
    }

    private func assertFails(_ code: String, _ work: () async throws -> Void, line: UInt = #line) async {
        do {
            try await work()
            XCTFail("expected \(code)", line: line)
        } catch { XCTAssertEqual((error as? PlayError)?.code, code, line: line) }
    }

    private func names() -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []).sorted() }
    private func targets() -> [String] { server.requests.map { String($0.target.split(separator: "?")[0]) } }

    // MARK: One game

    func testOneGameCanBeMeasuredAndRemoved() async throws {
        let moss = try sample(), fern = try sample("fern", text: "two", size: 5000), store = store()
        publish(moss)
        publish(fern, at: "/edge/fern/game.json")
        let missing = await store.size(of: moss.game)
        XCTAssertNil(missing)
        try await assertHas(store.content(for: fern.game), fern)
        var running: GameContent? = try await store.content(for: moss.game)
        let size = await store.size(of: moss.game), other = await store.size(of: fern.game), all = await store.usage()
        XCTAssertGreaterThan(size ?? 0, moss.files.reduce(0) { $0 + $1.data.count })
        XCTAssertEqual((size ?? 0) + (other ?? 0), all)

        let early = await store.remove(moss.game)
        XCTAssertFalse(early, "its files are in use")
        try await assertHas(running, moss)
        running = nil
        let removed = await store.remove(moss.game), again = await store.remove(moss.game)
        XCTAssertTrue(removed)
        XCTAssertTrue(again, "there is nothing left to remove")
        let gone = await store.contains(moss.game), after = await store.size(of: moss.game), kept = await store.usage()
        XCTAssertFalse(gone)
        XCTAssertNil(after)
        XCTAssertEqual(kept, other)

        // It comes back like any other game.
        try await assertHas(store.content(for: moss.game), moss)
    }

    // MARK: Finding it

    func testAGameFromTheEdge() async throws {
        let sample = try sample(), store = store()
        publish(sample)
        try await assertHas(store.content(for: sample.game), sample)
        XCTAssertEqual(targets(), ["/edge/moss/game.json", sample.cdn])
        XCTAssertEqual(server.requests.first?.target, "/edge/moss/game.json?digest=\(sample.game.sha256!)")
        for header in ["cookie:", "authorization:", "referer:"] { XCTAssertFalse(server.requests[1].headers.contains(header)) }

        // Another start of the app finds it on the disk.
        try await assertHas(self.store().content(for: sample.game), sample)
        XCTAssertEqual(server.requests.count, 2)
        let contains = await store.contains(sample.game)
        XCTAssertTrue(contains)
        XCTAssertEqual(names(), [sample.game.sha256! + ".game"])
        XCTAssertFalse(try String(contentsOf: directory.appendingPathComponent(names()[0] + "/list"), encoding: .utf8).contains(sample.archive.key))
    }

    func testTheSiteAnswersWhenTheEdgeCannot() async throws {
        let sample = try sample()
        publish(sample, at: "/game/moss/game.json")
        for status in ["404 Not Found", "503 Service Unavailable"] {
            server.on("/edge/moss/game.json") { _, client in client.head(status, ["Content-Length": "0"]) }
            let store = store()
            try await assertHas(store.content(for: sample.game), sample)
            await store.clear()
        }
        // A place that is down is not asked a second question.
        XCTAssertEqual(targets().filter { $0 == "/edge/moss/game.txt" }.count, 1)
    }

    /// The release decides, not the server: an old page beside a new site, and the other way round.
    func testBothKindsOfGamesFromMixedServers() async throws {
        let sample = try sample(), bundle = Data("var OnvoGame = {}".utf8)
        publish(sample, at: "/game/moss/game.json")
        server.on("/edge/moss/game.txt") { _, client in client.ok(Data("var OnvoGame = { old: 1 }".utf8)) }
        try await assertHas(store().content(for: sample.game), sample)

        var old = sample.game
        old.sha256 = SHA256Digest.hex(bundle)
        server.on("/edge/moss/game.json") { _, client in client.ok(sample.archive.canonicalJSON) }
        server.on("/game/moss/game.js") { _, client in client.ok(bundle) }
        guard case .bundle(let data) = try await store().content(for: old) else { return XCTFail("no bundle") }
        XCTAssertEqual(data, bundle)
    }

    func testADescriptionFromTheAPI() async throws {
        let sample = try sample(), store = store()
        publish(sample, at: "/nowhere")
        var private_ = sample.game
        private_.isPreview = true
        try await assertHas(store.content(of: sample.archive, for: private_), sample)
        try await assertHas(store.stored(private_), sample)
        XCTAssertEqual(targets(), [sample.cdn])
        private_.sha256 = SHA256Digest.hex(Data())
        await assertFails("wrong_release") { _ = try await store.content(of: sample.archive, for: private_) }
    }

    // MARK: Refusing it

    func testOnlyTheCDNHoldsArchives() {
        let live = URL(string: "https://onvo.me")!, local = URL(string: "http://127.0.0.1:41805")!
        func allowed(_ url: String, _ web: URL) -> Bool { BundleSource.isArchiveHost(URL(string: url)!, web: web) }
        for url in ["https://cdn.onvo.me/a", "https://cdn.oblien.com/a?b", "https://eu.cdn.oblien.com/a", "https://CDN.oblien.com/a"] {
            XCTAssertTrue(allowed(url, live), url)
            XCTAssertTrue(allowed(url, local), url)
        }
        for url in ["http://cdn.onvo.me/a", "https://cdn.onvo.me:8443/a", "https://u@cdn.onvo.me/a", "https://cdn.onvo.me.evil.example/a",
                    "https://evilcdn.oblien.com/a", "https://onvo.me/a", "file:///etc/passwd", "http://127.0.0.1:41805/a"] {
            XCTAssertFalse(allowed(url, live), url)
        }
        XCTAssertTrue(allowed("http://127.0.0.1:41805/a", local))
        XCTAssertFalse(allowed("http://127.0.0.1:80/a", local))
    }

    func testBrokenArchivesLeaveNothing() async throws {
        let sample = try sample(size: 300_000), store = store()
        let answers: [(String, String, HTTPFixture.Answer)] = [
            ("other bytes", "wrong_release", { _, client in client.ok(Data(count: sample.zip.count)) }),
            ("too short", "wrong_release", { _, client in client.ok(sample.zip.dropLast()) }),
            ("too long", "too_large", { _, client in client.head("200 OK", [:]); client.write(sample.zip + Data(count: 100)) }),
            ("gone", "missing", { _, client in client.head("404 Not Found", ["Content-Length": "0"]) }),
            ("elsewhere", "missing", { _, client in client.head("302 Found", ["Location": "/x", "Content-Length": "0"]) }),
        ]
        publish(sample)
        for (name, code, answer) in answers {
            server.on(sample.cdn, answer)
            do {
                _ = try await store.content(for: sample.game)
                XCTFail(name)
            } catch { XCTAssertEqual((error as? PlayError)?.code, code, name) }
            XCTAssertEqual(names(), [], name)
        }
        // The release was found, so the site has nothing to add.
        XCTAssertFalse(targets().contains { $0.hasPrefix("/game/") })
    }

    /// Every part matches its digest, and still the content was made up.
    func testADescriptionThatDoesNotFitItsArchive() async throws {
        let good = try sample(), store = store()
        let archive = good.archive
        let files = [GameArchive.File(path: "index.html", bytes: archive.plainBytes - 1), .init(path: "../a", bytes: 1)]
        let wrongKey = String(repeating: "1", count: 64)
        for (key, files, url) in [(wrongKey, archive.files, archive.url), (archive.key, files, archive.url),
                                  (archive.key, archive.files, "https://example.com/game.zip")] {
            let bad = GameArchive(url: url, fileID: "f", size: archive.size, sha256: archive.sha256, key: key, files: files)
            var game = good.game
            game.sha256 = bad.digest
            server.on("/edge/moss/game.json") { _, client in client.ok(bad.canonicalJSON) }
            server.on(good.cdn) { _, client in client.ok(good.zip) }
            await assertFails("wrong_release") { _ = try await store.content(for: game) }
        }
        XCTAssertEqual(names(), [])
    }

    // MARK: Disk

    func testDamagedGamesAreFetchedAgain() async throws {
        let sample = try sample()
        publish(sample)
        for (part, damage) in [("content", Data("x".utf8)), ("list", Data("[]".utf8)), ("seal", Data()), ("content", nil)] {
            _ = try await store().content(for: sample.game)
            let file = directory.appendingPathComponent(sample.game.sha256! + ".game/" + part)
            if let damage { try damage.write(to: file) } else { try FileManager.default.removeItem(at: file) }
            let before = server.requests.count
            try await assertHas(store().content(for: sample.game), sample)
            XCTAssertEqual(server.requests.count, before + 2, part)
        }
    }

    func testARunningGameIsNeverRemoved() async throws {
        let clock = Recorder<Void>()
        let store = store(capacity: 1500) { clock.append(()); return Date(timeIntervalSince1970: Double(clock.values.count) * 10) }
        let samples = try ["a", "b", "c"].map { try sample($0, text: $0, size: 600) }
        for sample in samples { publish(sample, at: "/edge/\(sample.game.id)/game.json") }

        var running: GameContent? = try await store.content(for: samples[0].game)
        _ = try await store.content(for: samples[1].game)
        _ = try await store.content(for: samples[2].game)
        var kept: [Bool] = []
        for sample in samples { kept.append(await store.contains(sample.game)) }
        XCTAssertEqual(kept, [true, false, true], "b was played after a, but a runs")
        await store.clear()
        try await assertHas(running, samples[0])
        XCTAssertEqual(names(), [samples[0].game.sha256! + ".game"])

        running = nil
        await store.clear()
        XCTAssertEqual(names(), [])
    }

    func testAFullPhoneIsSaidBeforeTheDownload() async throws {
        let sample = try sample()
        publish(sample)
        await assertFails("storage_full") { _ = try await self.store(free: 50 << 20).content(for: sample.game) }
        XCTAssertFalse(targets().contains(sample.cdn))
        // Zero means that the system does not know.
        try await assertHas(store(free: 0).content(for: sample.game), sample)
    }

    func testOldGamesMakeRoomForANewOne() async throws {
        let old = try sample("old"), new = try sample("new")
        for sample in [old, new] { publish(sample, at: "/edge/\(sample.game.id)/game.json") }
        _ = try await store().content(for: old.game)
        let needed = new.archive.size + new.archive.plainBytes + 50 << 20
        // Even without the old game there would not be enough, so it does not have to go.
        await assertFails("storage_full") { _ = try await self.store(free: needed - 10000).content(for: new.game) }
        await store(free: needed - 1).prefetch(new.game)
        XCTAssertEqual(names(), [old.game.sha256! + ".game"], "nobody has asked for the new one yet")

        try await assertHas(store(free: needed - 1).content(for: new.game), new)
        XCTAssertEqual(names(), [new.game.sha256! + ".game"])
    }

    func testWhatAnEndedAppLeftIsClearedAway() async throws {
        let draft = directory.appendingPathComponent(".\(UUID().uuidString).draft")
        try FileManager.default.createDirectory(at: draft, withIntermediateDirectories: true)
        try Data(count: 10).write(to: draft.appendingPathComponent("archive"))
        let sample = try sample()
        publish(sample)
        _ = try await store().content(for: sample.game)
        XCTAssertEqual(names(), [sample.game.sha256! + ".game"])
    }

    // MARK: Waiting for it

    func testProgressCoversDownloadAndUnpacking() async throws {
        let sample = try sample(size: 1 << 20), fractions = Recorder<Double>()
        publish(sample)
        let half = DispatchSemaphore(value: 0)
        server.on(sample.cdn) { _, client in
            client.head("200 OK", ["Content-Length": String(sample.zip.count)])
            client.write(sample.zip.prefix(sample.zip.count / 2))
            _ = half.wait(timeout: .now() + 8)
            client.write(sample.zip.dropFirst(sample.zip.count / 2))
        }
        let halfway = expectation(description: "halfway")
        halfway.assertForOverFulfill = false
        let play = Task { [store = store()] in
            try await store.content(for: sample.game) { fraction in
                fractions.append(fraction)
                if fraction > 0.45 { halfway.fulfill() }
            }
        }
        await fulfillment(of: [halfway], timeout: 8)
        XCTAssertEqual(try XCTUnwrap(fractions.values.last), 0.475, accuracy: 0.03)
        half.signal()
        _ = try await play.value
        XCTAssertEqual(fractions.values, fractions.values.sorted())
        XCTAssertTrue(fractions.values.allSatisfy { (0 ... 1).contains($0) })
    }

    func testGivingUpStopsTheDownloadAndCleansUp() async throws {
        let sample = try sample(size: 1 << 20), store = store()
        publish(sample)
        let started = expectation(description: "started"), ended = expectation(description: "ended")
        server.on(sample.cdn) { _, client in
            client.head("200 OK", ["Content-Length": String(sample.zip.count)])
            started.fulfill()
            for byte in sample.zip {
                guard client.write(Data([byte])) else { break }
                Thread.sleep(forTimeInterval: 0.001)
            }
            ended.fulfill()
        }
        let play = Task { try await store.content(for: sample.game) }
        await fulfillment(of: [started], timeout: 8)
        play.cancel()
        await assertFails("cancelled") { _ = try await play.value }
        await fulfillment(of: [ended], timeout: 8)
        for _ in 0 ..< 400 where !names().isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(names(), [])
    }

    /// The person looks at another app, and the system ends the connection.
    func testACutDownloadGoesOnWhereItStopped() async throws {
        let sample = try sample(size: 1 << 20), zip = sample.zip, half = zip.count / 2, fractions = Recorder<Double>()
        publish(sample)
        server.on(sample.cdn) { request, client in
            if request.headers.contains("range: bytes=\(half)-\r\n") {
                client.head("206 Partial Content", ["Content-Length": "\(zip.count - half)", "Content-Range": "bytes \(half)-\(zip.count - 1)/\(zip.count)"])
                client.write(zip.dropFirst(half))
            } else {
                client.head("200 OK", ["Content-Length": String(zip.count)])
                client.write(zip.prefix(half))
            }
        }
        try await assertHas(store().content(for: sample.game) { fractions.append($0) }, sample)
        XCTAssertEqual(targets().filter { $0 == sample.cdn }.count, 2)
        XCTAssertEqual(fractions.values, fractions.values.sorted())
    }

    func testACutDownloadThatCannotGoOnFails() async throws {
        let sample = try sample(size: 1 << 20), zip = sample.zip, store = store()
        publish(sample)
        // This server knows no ranges and starts over, and the second one never sends anything more.
        server.on(sample.cdn) { _, client in
            client.head("200 OK", ["Content-Length": String(zip.count)])
            client.write(zip.prefix(zip.count / 2))
        }
        await assertFails("unavailable") { _ = try await store.content(for: sample.game) }
        server.on(sample.cdn) { request, client in
            guard !request.headers.contains("range:") else { return }
            client.head("200 OK", ["Content-Length": String(zip.count)])
            client.write(zip.prefix(zip.count / 2))
        }
        do {
            _ = try await store.content(for: sample.game)
            XCTFail("the second half never came")
        } catch {
            // Foundation has another name for this on Linux.
            XCTAssertTrue([.offline, PlayError("unavailable")].contains(error as? PlayError), "\(error)")
        }
        XCTAssertEqual(targets().filter { $0 == sample.cdn }.count, 4)
        XCTAssertEqual(names(), [])
    }

    /// Both get the same open files. Otherwise the game would count as closed with the first of them.
    func testTwoStartsOfOneStoredGameShareIt() async throws {
        let sample = try sample(size: 3 << 20)
        publish(sample)
        _ = try await store().content(for: sample.game)
        let store = store()
        async let first = store.content(for: sample.game)
        async let second = store.content(for: sample.game)
        guard case (.files(let one), .files(let two)) = try await (first, second) else { return XCTFail("no files") }
        XCTAssertTrue(one === two)
        XCTAssertEqual(server.requests.count, 2)
    }

    func testTwoStartsOfADamagedGameFetchItOnce() async throws {
        let sample = try sample(size: 3 << 20)
        publish(sample)
        _ = try await store().content(for: sample.game)
        try Data("x".utf8).write(to: directory.appendingPathComponent(sample.game.sha256! + ".game/seal"))
        let store = store()
        async let first = store.content(for: sample.game)
        async let second = store.content(for: sample.game)
        try await assertHas(first, sample)
        try await assertHas(second, sample)
        XCTAssertEqual(server.requests.count, 4)
        XCTAssertEqual(names(), [sample.game.sha256! + ".game"])
    }

    // MARK: Ahead of time

    func testOnlySmallGamesAreLoadedAhead() async throws {
        let sample = try sample(size: 5000)
        publish(sample)
        await store(limits: .init(ahead: 5000)).prefetch(sample.game)
        XCTAssertFalse(targets().contains(sample.cdn))
        await store(limits: .init(ahead: 10000)).prefetch(sample.game)
        XCTAssertTrue(targets().contains(sample.cdn))
        XCTAssertEqual(names(), [sample.game.sha256! + ".game"])
    }

    /// The person taps Play while the app is still finding out how large the game is.
    func testAPlayerIsNotBoundByTheRulesForPrefetching() async throws {
        let sample = try sample(size: 5000), store = store(limits: .init(ahead: 5000))
        publish(sample)
        let asked = expectation(description: "asked"), answer = DispatchSemaphore(value: 0)
        asked.assertForOverFulfill = false
        server.on("/edge/moss/game.json") { _, client in
            asked.fulfill()
            _ = answer.wait(timeout: .now() + 8)
            client.ok(sample.archive.canonicalJSON)
        }
        let ahead = Task { await store.prefetch(sample.game) }
        await fulfillment(of: [asked], timeout: 8)
        let play = Task { try await store.content(for: sample.game) }
        // Whether it joins in time or comes late, it must get the game.
        try await Task.sleep(for: .milliseconds(50))
        answer.signal()
        answer.signal()
        try await assertHas(play.value, sample)
        await ahead.value
    }
}
