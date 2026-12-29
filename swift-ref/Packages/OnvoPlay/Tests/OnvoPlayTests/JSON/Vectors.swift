import Foundation
import XCTest
@testable import OnvoPlay

/// Golden files written by apps/ios/scripts/play-vectors.mjs from the JavaScript SDK.
enum Vectors {
    static func load(_ name: String) throws -> JSONValue {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "Vectors/play-" + name, withExtension: "json"))
        return try JSONValue(parsing: String(contentsOf: url, encoding: .utf8))
    }
}

extension JSONValue {
    subscript(_ index: Int) -> JSONValue { array![index] }
}
