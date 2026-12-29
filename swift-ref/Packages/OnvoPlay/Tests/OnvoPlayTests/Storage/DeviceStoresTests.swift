import XCTest
@testable import OnvoPlay

final class DeviceStoresTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func documents(_ bucket: String = "guest:moss") -> DeviceDocuments {
        DeviceDocuments(directory: directory, bucket: bucket, now: { Date(timeIntervalSince1970: 1_700_000_000.25) })
    }

    private func json(_ text: String) -> RawJSON { RawJSON(trusted: text) }

    private func assertFails(_ code: String, line: UInt = #line, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail("expected \(code)", line: line)
        } catch {
            XCTAssertEqual((error as? PlayError)?.code, code, line: line)
        }
    }

    private func files() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    }

    func testRevisionsProtectADocument() async throws {
        let store = documents()
        let none = try await store.get("map")
        XCTAssertNil(none)
        let first = try await store.set("map", json(#"{"b":1.50,"a":[null,"é"]}"#), revision: nil)
        XCTAssertEqual(first.updatedAt, "2023-11-14T22:13:20.250Z")
        XCTAssertNoThrow(try DocumentRules.check(revision: first.revision))
        await assertFails("conflict") { _ = try await store.set("map", self.json("1"), revision: nil) }
        await assertFails("conflict") { try await store.delete("map", revision: UUID().uuidString.lowercased()) }

        // Another instance sees what the first one wrote, as after a restart.
        let restarted = documents()
        let read = try await restarted.get("map")
        XCTAssertEqual(read, StoredDocument(meta: first, value: json(#"{"b":1.5,"a":[null,"é"]}"#)))
        XCTAssertEqual(first.bytes, read?.value.byteCount)

        let second = try await restarted.set("map", .null, revision: first.revision)
        let null = try await store.get("map")
        XCTAssertEqual(null?.value, .null)
        try await store.delete("map", revision: second.revision)
        let empty = try await restarted.list()
        XCTAssertEqual(empty, [])
        await assertFails("conflict") { try await store.delete("map", revision: second.revision) }
    }

    func testNamesAndValuesAreChecked() async throws {
        let store = documents()
        for key in ["", "-a", ".a", "a/b", "a b", "é", "a\n", String(repeating: "a", count: 65)] {
            await assertFails("validation_failed") { _ = try await store.get(key) }
        }
        for revision in ["", "x", "ABCDEF01-0000-0000-0000-000000000000", "abcdef01-0000-0000-0000-00000000000"] {
            await assertFails("validation_failed") { _ = try await store.set("a", .null, revision: revision) }
        }
        let nested = { (depth: Int, core: String) in
            RawJSON(trusted: String(repeating: "[", count: depth) + core + String(repeating: "]", count: depth))
        }
        _ = try await store.set("deep", nested(32, "1"), revision: nil)
        _ = try await store.set("deeper", nested(33, ""), revision: nil)
        let long = { (count: Int) in RawJSON(trusted: "\"" + String(repeating: "a", count: count) + "\"") }
        let longest = DocumentRules.maxDocumentBytes - 2 // the quotes count
        _ = try await store.set("long", long(longest), revision: nil)
        for bad in [nested(33, "1"), nested(34, ""), nested(100_000, ""), long(longest + 1), json("1e999"), json("{"), json("")] {
            await assertFails("validation_failed") { _ = try await store.set("bad", bad, revision: nil) }
        }
    }

    func testQuotas() async throws {
        let many = documents("many")
        for index in 0 ..< 64 { _ = try await many.set("k\(index)", .null, revision: nil) }
        await assertFails("quota_exceeded") { _ = try await many.set("one-more", .null, revision: nil) }
        let keys = try await many.list().map(\.key)
        XCTAssertEqual(keys, keys.sorted())

        let large = documents("large")
        let full = json("\"" + String(repeating: "a", count: 32766) + "\"")
        var last: DocumentMeta?
        for index in 0 ..< 8 { last = try await large.set("k\(index)", full, revision: nil) }
        await assertFails("quota_exceeded") { _ = try await large.set("more", .null, revision: nil) }
        // Replacing a document only counts the difference.
        _ = try await large.set("k7", full, revision: last?.revision)
    }

    func testConcurrentWritersNeverLoseADocument() async throws {
        let stores = (0 ..< 4).map { _ in documents() }
        let start = try await stores[0].set("shared", json("0"), revision: nil)
        let wins = await withTaskGroup(of: Bool.self) { group in
            for index in 0 ..< 40 {
                group.addTask {
                    _ = try? await stores[index % 4].set("k\(index)", RawJSON(index), revision: nil)
                    return (try? await stores[index % 4].set("shared", RawJSON(1), revision: start.revision)) != nil
                }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        XCTAssertEqual(wins, 1)
        let count = try await documents().list().count
        XCTAssertEqual(count, 41)
        XCTAssertEqual(try files().count, 1, "no drafts stay behind")
    }

    func testDamagedFileIsSetAside() async throws {
        let store = documents()
        _ = try await store.set("a", json("1"), revision: nil)
        let file = try XCTUnwrap(files().first)
        try Data(contentsOf: file).dropLast(3).write(to: file)
        let empty = try await store.list()
        XCTAssertEqual(empty, [])
        _ = try await store.set("a", json("2"), revision: nil)
        XCTAssertEqual(try files().map(\.pathExtension).sorted(), ["damaged", "documents"])
    }

    func testADamagedValueNeverReachesTheGame() async throws {
        let store = documents()
        _ = try await store.set("good", json("1"), revision: nil)
        let meta = try await store.set("bad", json(#"{"a":2}"#), revision: nil)
        let file = try XCTUnwrap(files().first)
        let text = try String(contentsOf: file, encoding: .utf8)
        try Data(text.replacingOccurrences(of: #"\":2}"#, with: #"\":2]"#).utf8).write(to: file)
        await assertFails("storage_unavailable") { _ = try await store.get("bad") }
        let good = try await store.get("good")
        XCTAssertEqual(good?.value, json("1"))
        _ = try await store.set("bad", json("3"), revision: meta.revision)
        let repaired = try await store.get("bad")
        XCTAssertEqual(repaired?.value, json("3"))
    }

    func testUnreadableStorageIsNotMistakenForAnEmptyOne() async throws {
        let store = documents()
        // A folder in place of the file cannot be read, like a file before the first unlock.
        try FileManager.default.createDirectory(at: DocumentFile(directory: directory, bucket: "guest:moss").url,
                                                withIntermediateDirectories: true)
        await assertFails("storage_unavailable") { _ = try await store.list() }
        await assertFails("storage_unavailable") { _ = try await store.set("a", .null, revision: nil) }
    }

    func testBucketsAreSeparateAndMayHaveAnyName() async throws {
        for bucket in ["a", "A", "../../a", "", "💾/\0", String(repeating: "x", count: 5000)] {
            let store = documents(bucket)
            let before = try await store.list()
            XCTAssertEqual(before, [], bucket)
            _ = try await store.set("k", .null, revision: nil)
        }
        XCTAssertEqual(try files().count, 6)
    }

    func testSoloSave() async throws {
        let save = DeviceSoloSave(directory: directory, bucket: "moss")
        let other = DeviceSoloSave(directory: directory, bucket: "moss:preview")
        var loaded = await save.load()
        XCTAssertNil(loaded)
        await save.store(json(#"{"level":2}"#))
        loaded = await DeviceSoloSave(directory: directory, bucket: "moss").load()
        XCTAssertEqual(loaded, json(#"{"level":2}"#))
        loaded = await other.load()
        XCTAssertNil(loaded)
        try Data(#"{"level":"#.utf8).write(to: XCTUnwrap(files().first))
        loaded = await save.load()
        XCTAssertNil(loaded)
        await save.clear()
        XCTAssertEqual(try files(), [])
    }
}
