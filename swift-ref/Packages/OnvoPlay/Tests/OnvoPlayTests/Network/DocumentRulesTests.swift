import XCTest
@testable import OnvoPlay

final class DocumentRulesTests: XCTestCase {
    func testSizesMatchTheJavaScriptSDK() throws {
        let vectors = try Vectors.load("documents")
        let limits = [DocumentRules.maxKeys, DocumentRules.maxDocumentBytes, DocumentRules.maxBucketBytes, DocumentRules.maxDepth]
        XCTAssertEqual(limits, ["keys", "document", "bucket", "depth"].map { vectors["limits"]![$0]?.int })
        for item in vectors["documents"]!.array! {
            XCTAssertEqual(try? DocumentRules.bytes(of: RawJSON(trusted: item[0].string!)), item[1].int, item[0].string!)
        }
        for item in vectors["sized"]!.array! {
            let text = item[0].string! + String(repeating: item[1].string!, count: item[2].int!) + item[3].string!
            XCTAssertEqual(try? DocumentRules.bytes(of: RawJSON(trusted: text)), item[4].int, "\(item[1]) × \(item[2])")
        }
        XCTAssertThrowsError(try DocumentRules.bytes(of: RawJSON(trusted: "1e999")))
        XCTAssertThrowsError(try DocumentRules.bytes(of: RawJSON(trusted: "{")))
    }

    func testKeys() {
        for key in ["a", "Slot.1_b-c", "0", String(repeating: "k", count: 64)] { XCTAssertNoThrow(try DocumentRules.check(key: key)) }
        for key in ["", ".a", "-a", "_a", "a/b", "a b", "é", "a\n", String(repeating: "k", count: 65)] {
            XCTAssertThrowsError(try DocumentRules.check(key: key), key) { XCTAssertEqual($0 as? PlayError, .validationFailed) }
        }
    }

    func testRevisions() {
        XCTAssertNoThrow(try DocumentRules.check(revision: "308996c1-67b6-487a-bed3-f2bc676182c1"))
        for revision in ["", "308996C1-67b6-487a-bed3-f2bc676182c1", "308996c1067b6-487a-bed3-f2bc676182c1", "308996c1-67b6-487a-bed3-f2bc676182c", "308996c1-67b6-487a-bed3-f2bc676182cg"] {
            XCTAssertThrowsError(try DocumentRules.check(revision: revision), revision)
        }
    }
}
