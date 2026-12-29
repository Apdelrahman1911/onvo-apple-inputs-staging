import XCTest
@testable import OnvoPlay

final class ArchiveTests: XCTestCase {
    private var folder: TemporaryFolder!
    private var vector: ArchiveVector!

    override func setUpWithError() throws {
        folder = try TemporaryFolder()
        vector = try ArchiveVector()
    }

    private func unpack(_ zip: Data, key: String? = nil, plainBytes: Int? = nil) throws -> Data {
        let output = try folder.file("content")
        var digest = SHA256Hasher()
        try ArchiveFile.unpack(ReadableFile(folder.file("game.zip", zip)), key: key ?? vector.archive.key,
                               plainBytes: plainBytes ?? vector.plain.count, to: WritableFile(output), digest: &digest)
        let content = try Data(contentsOf: output)
        XCTAssertEqual(digest.finalize(), SHA256Digest.hex(content))
        return content
    }

    // MARK: Building blocks

    /// FIPS 197 appendix C.3, RFC 2202 test 2, and RFC 6070 tests 2 and 5.
    func testPublishedVectors() throws {
        let aes = try AES256(key: Array(0 ..< 32))
        let block = (0 ..< 16).map { UInt8($0 * 0x11) }
        let encrypted = try (block + block).withUnsafeBytes { try aes.encrypt($0) }
        XCTAssertEqual(SHA256Digest.hex(encoding: encrypted), String(repeating: "8ea2b7ca516745bfeafc49904b496089", count: 2))

        var code = HMACSHA1(key: Array("Jefe".utf8))
        code.update(Array("what do ya want ".utf8))
        code.update(Array("for nothing?".utf8))
        XCTAssertEqual(SHA256Digest.hex(encoding: code.finalize()), "effcdf6ae5eb2fa2d27416d5f184df9c259a7c79")

        XCTAssertEqual(SHA256Digest.hex(encoding: PBKDF2.key(password: Array("password".utf8), salt: Array("salt".utf8), rounds: 2, count: 20)),
                       "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957")
        XCTAssertEqual(SHA256Digest.hex(encoding: PBKDF2.key(password: Array("passwordPASSWORDpassword".utf8),
                                                             salt: Array("saltSALTsaltSALTsaltSALTsaltSALTsalt".utf8), rounds: 4096, count: 25)),
                       "3d2eec4fe41c849b80c8d83662c0e44a8b291a964cf2f07038")
    }

    func testDigestsDoNotDependOnThePieces() {
        let data = Data((0 ..< 1000).map { UInt8(truncatingIfNeeded: $0 * 7) })
        for size in [1, 55, 56, 63, 64, 65, 200] {
            var pieces = SHA256Hasher()
            var code = HMACSHA1(key: [1, 2, 3])
            for start in stride(from: 0, to: data.count, by: size) {
                let piece = data[start ..< min(data.count, start + size)]
                pieces.update(piece)
                code.update(Array(piece))
            }
            var whole = HMACSHA1(key: [1, 2, 3])
            whole.update(Array(data))
            XCTAssertEqual(pieces.finalize(), SHA256Digest.hex(data), "\(size)")
            XCTAssertEqual(code.finalize(), whole.finalize(), "\(size)")
        }
    }

    // MARK: Reading

    func testReadsWhatTheWebPacked() throws {
        XCTAssertEqual(try unpack(vector.zip), vector.plain)
    }

    func testWrongKeyAndWrongSize() throws {
        assertPlayError("wrong_release") { _ = try unpack(vector.zip, key: String(repeating: "0", count: 64)) }
        for bytes in [0, vector.plain.count - 1, vector.plain.count + 1, 250 << 20] {
            assertPlayError("wrong_release", { _ = try unpack(vector.zip, plainBytes: bytes) }, "\(bytes)")
        }
    }

    func testNoChangedByteGoesUnnoticed() throws {
        let salt = 54, content = salt + 18, code = content + vector.plain.count
        for (name, place) in [("salt", salt), ("salt", salt + 15), ("verifier", salt + 16), ("content", content),
                              ("content", content + 12345), ("content", code - 1), ("code", code), ("code", code + 9)] {
            var zip = vector.zip
            zip[place] ^= 1
            assertPlayError("wrong_release", { _ = try unpack(zip) }, "\(name) at \(place)")
        }
    }

    func testCutAndExtendedFiles() throws {
        for count in [0, 1, 21, 22, 30, 92, 1000, vector.zip.count - 1] {
            assertPlayError("wrong_release", { _ = try unpack(vector.zip.prefix(count)) }, "\(count)")
        }
        assertPlayError("wrong_release") { _ = try unpack(vector.zip + Data(count: 1)) }
        assertPlayError("wrong_release") { _ = try unpack(Data(count: 1) + vector.zip) }
        assertPlayError("wrong_release") { _ = try unpack(vector.zip + vector.zip) }
    }

    /// Offsets, lengths and counts at the end of the file, with the largest values there are.
    func testHostileNumbers() throws {
        let end = vector.zip.count - 22, directory = end - 70
        let fields: [(String, Int, Int)] = [
            ("disk", end + 4, 2), ("directory disk", end + 6, 2), ("entries here", end + 8, 2), ("entries", end + 10, 2),
            ("directory size", end + 12, 4), ("directory offset", end + 16, 4), ("comment", end + 20, 2),
            ("method", directory + 10, 2), ("packed size", directory + 20, 4), ("size", directory + 24, 4),
            ("name length", directory + 28, 2), ("extra length", directory + 30, 2), ("entry comment", directory + 32, 2),
            ("local offset", directory + 42, 4), ("field length", directory + 52, 2),
            ("local name length", 26, 2), ("local extra length", 28, 2),
        ]
        for (name, place, count) in fields {
            for value in [UInt8(0xFF), 0x7F] {
                var zip = vector.zip
                zip.replaceSubrange(place ..< place + count, with: repeatElement(value, count: count))
                assertPlayError("wrong_release", { _ = try unpack(zip) }, name)
            }
        }
    }

    /// Every single byte around the data, changed in ways that move numbers a little and a lot.
    func testAChangedByteNeverMovesTheData() throws {
        let file = try ReadableFile(folder.file("game.zip", vector.zip))
        let start = try ArchiveFormat.locateData(in: file, plainBytes: vector.plain.count)
        let end = start + vector.plain.count + 28
        for place in Array(0 ..< start) + Array(end ..< vector.zip.count) {
            for change in [UInt8(1), 0x10, 0x80, 0xFF] {
                var zip = vector.zip
                zip[place] ^= change
                let changed = try ReadableFile(folder.file("changed.zip", zip))
                do {
                    let found = try ArchiveFormat.locateData(in: changed, plainBytes: vector.plain.count)
                    // Another place is only possible where the local header says so, and the code covers that.
                    XCTAssertTrue(found == start || (26 ..< 30).contains(place), "byte \(place)")
                    XCTAssertLessThanOrEqual(found + vector.plain.count + 28, zip.count)
                } catch { XCTAssertEqual((error as? PlayError)?.code, "wrong_release", "byte \(place)") }
            }
        }
    }

    // MARK: Writing

    private func sources(_ files: [(String, Data)]) throws -> [PackedGame.Source] {
        try files.enumerated().map { index, file in
            PackedGame.Source(path: file.0, file: try folder.file("source\(index)", file.1))
        }
    }

    /// Sizes around the pieces and blocks the packer works with.
    func testRoundTrip() async throws {
        let page = Data("<p>Hi</p>".utf8)
        for bytes in [0, 1, 7, 8, 16, (1 << 20) - page.count, (1 << 20) + 5] {
            let noise = Data((0 ..< bytes).map { UInt8(truncatingIfNeeded: $0 &* 31 &+ $0 >> 8) })
            let zip = try folder.file("packed.zip")
            let game = try await PackedGame.pack(sources([("index.html", page), ("a/b.bin", noise), ("none", Data())]), to: zip)
            let data = try Data(contentsOf: zip)
            XCTAssertEqual(game.files.map(\.bytes), [page.count, bytes, 0])
            XCTAssertEqual(game.size, data.count)
            XCTAssertEqual(game.sha256, SHA256Digest.hex(data))
            XCTAssertLessThanOrEqual(game.size, page.count + bytes + ArchiveFormat.maximumOverhead)
            XCTAssertEqual(try unpack(data, key: game.key, plainBytes: page.count + bytes), page + noise, "\(bytes)")
        }
    }

    /// The web SDK's `extractArchive` has read exactly this file, so it must not change by accident.
    func testPackingIsStable() throws {
        let zip = try folder.file("packed.zip")
        let game = try PackedGame.pack(sources([("index.html", Data("<p>Hi</p>".utf8)), ("a.txt", Data("a".utf8))]), to: zip,
                                       key: String(repeating: "0123456789abcdef", count: 4), salt: Array(0 ..< 16))
        XCTAssertEqual(game.sha256, Self.stableDigest)
        XCTAssertEqual(game.keySHA256, "a8ae6e6ee929abea3afcfc5258c8ccd6f85273e0d4626d26c7279f3250f77c8e")
    }

    private static let stableDigest = "a52f0be975d9ebe32bb7348e7164addcae814689ccf99250e88fb4d3d72ce27a"

    func testEveryPackHasItsOwnKey() async throws {
        let files = try sources([("game.js", Data("var OnvoGame = {}".utf8))])
        let first = try await PackedGame.pack(files, to: folder.file("1.zip"))
        let second = try await PackedGame.pack(files, to: folder.file("2.zip"))
        XCTAssertTrue(ArchiveFormat.isKey(first.key))
        XCTAssertNotEqual(first.key, second.key)
        XCTAssertNotEqual(first.sha256, second.sha256)
    }

    func testRefusedGamesLeaveNothingBehind() async throws {
        let page = Data("<p>".utf8), zip = try folder.file("packed.zip")
        for files in [[], [("index.html", Data())], [("a.html", page)], [("index.html", page), ("../a", page)], [("game.js", page), ("b", page)]] {
            do {
                _ = try await PackedGame.pack(sources(files), to: zip)
                XCTFail("\(files.map(\.0))")
            } catch { XCTAssertEqual(error as? PlayError, .validationFailed) }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: zip.path))
    }

    #if os(Linux)
    func testAFullDiskIsNamed() throws {
        let full = try WritableFile(URL(fileURLWithPath: "/dev/full"))
        assertPlayError("storage_full") { try full.write(Data(count: 10)) }
    }
    #endif
}
