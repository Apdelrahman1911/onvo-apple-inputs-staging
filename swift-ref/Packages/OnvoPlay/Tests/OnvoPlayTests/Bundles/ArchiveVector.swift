import Foundation
import XCTest
@testable import OnvoPlay

/// A small game that `packGame` of the web SDK packed: a page, a script and an empty file.
struct ArchiveVector {
    let zip: Data
    let plain: Data
    /// What the server says about it, as text, with the digest it computes.
    let description: Data
    let digest: String
    /// The same with file names and an address full of characters that need care in JSON.
    let oddDescription: Data
    let oddDigest: String

    private struct Recorded: Decodable {
        struct Entry: Decodable { let text: String, digest: String }
        let plain: Entry, odd: Entry
    }

    init() throws {
        func file(_ name: String, _ type: String) throws -> Data {
            try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: "Vectors/archive/" + name, withExtension: type)))
        }
        zip = try file("game", "zip")
        plain = try file("plain", "bin")
        let recorded = try JSONDecoder().decode(Recorded.self, from: file("descriptions", "json"))
        (description, digest) = (Data(recorded.plain.text.utf8), recorded.plain.digest)
        (oddDescription, oddDigest) = (Data(recorded.odd.text.utf8), recorded.odd.digest)
    }

    var archive: GameArchive { get throws { try JSONDecoder().decode(GameArchive.self, from: description) } }
}

/// A folder that is gone after the test.
final class TemporaryFolder {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)

    init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }

    deinit { try? FileManager.default.removeItem(at: url) }

    func file(_ name: String, _ content: Data? = nil) throws -> URL {
        let file = url.appendingPathComponent(name)
        try content?.write(to: file)
        return file
    }
}

func assertPlayError(_ code: String, _ work: () throws -> Void, _ message: String = "", line: UInt = #line) {
    XCTAssertThrowsError(try work(), message, line: line) { XCTAssertEqual(($0 as? PlayError)?.code, code, message, line: line) }
}
