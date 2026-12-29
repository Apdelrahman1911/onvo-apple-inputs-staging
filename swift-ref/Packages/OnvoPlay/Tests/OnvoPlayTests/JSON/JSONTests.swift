import XCTest
@testable import OnvoPlay

final class JSONTests: XCTestCase {
    func testWritesTheSameTextAsJavaScript() throws {
        for pair in try Vectors.load("json")["roundTrips"]!.array! {
            let (input, expected) = (pair[0].string!, pair[1].string!)
            XCTAssertEqual(try Array(JSONValue(parsing: input).raw.text.utf8), Array(expected.utf8), input)
            // Text from an encoder is already canonical, so reading it again changes nothing.
            XCTAssertEqual(try JSONValue(parsing: expected).raw.text, expected)
            XCTAssertNoThrow(try RawJSON(validating: input), input)
        }
    }

    func testCountsStringLengthLikeJavaScript() throws {
        for pair in try Vectors.load("json")["lengths"]!.array! {
            guard case .string(let text) = try JSONValue(parsing: pair[0].string!) else { return XCTFail() }
            XCTAssertEqual(text.utf16Count, pair[1].int, text.escaped)
        }
    }

    func testRefusesWhatJavaScriptRefuses() throws {
        for item in try Vectors.load("json")["invalid"]!.array! {
            let text = item.string!
            XCTAssertThrowsError(try JSONValue(parsing: text), text)
            XCTAssertThrowsError(try RawJSON(validating: text), text)
            XCTAssertThrowsError(try JSONSlices("{\"a\":" + text + "}"), text)
        }
    }

    func testStringsConvertBothWays() throws {
        for text in ["", "plain", "\"\\/\n\r\t\u{8}\u{c}\u{0}\u{1f}", "é 漢 😀 \u{2028}", "e\u{301}"] {
            XCTAssertEqual(JSONString(text).value, text)
            XCTAssertEqual(try JSONValue(parsing: RawJSON(text).text).string, text)
        }
        XCTAssertEqual(try JSONValue(parsing: #""a\ud83d""#).string, "a\u{fffd}")
        XCTAssertNotEqual(JSONString("é"), JSONString("e\u{301}"), "JavaScript compares code units")
    }

    func testLimits() throws {
        let deep = String(repeating: "[", count: 10) + String(repeating: "]", count: 10)
        XCTAssertNoThrow(try RawJSON(validating: deep, maxDepth: 10))
        XCTAssertThrowsError(try RawJSON(validating: deep, maxDepth: 9)) { XCTAssertEqual($0 as? JSONError, .tooDeep) }
        XCTAssertThrowsError(try JSONValue(parsing: deep, maxDepth: 9)) { XCTAssertEqual($0 as? JSONError, .tooDeep) }
        XCTAssertThrowsError(try RawJSON(validating: deep, maxBytes: 19)) { XCTAssertEqual($0 as? JSONError, .tooLarge) }
    }

    func testValidatedTextIsKeptAsItIs() throws {
        XCTAssertEqual(try RawJSON(validating: "{\"b\": 1.0, \"a\":-0}").text, "{\"b\": 1.0, \"a\":-0}")
        XCTAssertEqual(try RawJSON(validating: " \n[1] ").text, "[1]")
    }

    func testSlicesKeepTheSourceText() throws {
        let slices = try JSONSlices(#" {"type":"event", "data" : {"b":1.0,"a":[ 1e2 ]} ,"data2":"\u0061","type":"last"} "#)
        XCTAssertEqual(slices["data"]?.text, #"{"b":1.0,"a":[ 1e2 ]}"#)
        XCTAssertEqual(slices["data2"]?.text, #""\u0061""#)
        XCTAssertEqual(slices.string("type"), "last")
        XCTAssertNil(slices["missing"])
        XCTAssertThrowsError(try JSONSlices("[]"))
        XCTAssertEqual(try RawJSON(trusted: "[1, {\"a\":2} ]").elements().map(\.text), ["1", "{\"a\":2}"])
        XCTAssertEqual(try RawJSON(trusted: "[]").elements(), [])
    }

    func testVeryDeepPayloadsAreCutOutSafely() throws {
        let deep = String(repeating: "[", count: 200_000) + String(repeating: "]", count: 200_000)
        XCTAssertEqual(try JSONSlices("{\"data\":" + deep + "}")["data"]?.byteCount, 400_000)
    }

    func testBuildsObjectsInOrderAndLeavesOutNil() {
        XCTAssertEqual(RawJSON.object([("a", nil), ("z", RawJSON(1)), ("b\"", nil), ("c", RawJSON("x\"y")), ("d", .null)]).text,
                       #"{"z":1,"c":"x\"y","d":null}"#)
        XCTAssertEqual(RawJSON.object([]).text, "{}")
        XCTAssertEqual(RawJSON.array([RawJSON(true), RawJSON(0.5)]).text, "[true,0.5]")
    }

    func testReadsWholeNumbersOnlyWhenExact() throws {
        XCTAssertEqual(try JSONValue(parsing: "9007199254740991").int, 9_007_199_254_740_991)
        XCTAssertNil(try JSONValue(parsing: "1e300").int)
        XCTAssertNil(try JSONValue(parsing: "1.5").int)
        XCTAssertNil(try JSONValue(parsing: "1e999").double)
    }
}
