import XCTest
@testable import OnvoPlay

final class MotionTests: XCTestCase {
    func testOutgoingPacketsMatchTheJavaScriptWriter() throws {
        for (number, sequence) in try Vectors.load("motion")["upstream"]!.array!.enumerated() {
            var writer = MotionWriter()
            for (step, item) in sequence.array!.enumerated() {
                let packet = writer.encode(name: item[0].string!, data: try JSONValue(parsing: item[1].string!),
                                           scope: item[2].string, compact: item[3].bool!)
                XCTAssertEqual(packet.map(hex), item[4].string, "sequence \(number), step \(step): \(item[1].string!)")
            }
        }
    }

    func testIncomingPacketsMatchTheJavaScriptReader() throws {
        for (number, sequence) in try Vectors.load("motion")["downstream"]!.array!.enumerated() {
            var reader = MotionReader()
            var received: [JSONValue] = []
            var failed = false
            for packet in sequence["packets"]!.array! where !failed {
                var batch: [JSONValue] = []
                do {
                    try reader.read(bytes(packet.string!)) { sample in
                        batch.append(.array([sample.from, sample.name, sample.data.text].map { .string(JSONString($0)) }))
                    }
                } catch {
                    failed = true
                }
                received.append(.array(batch))
            }
            XCTAssertEqual(failed, sequence["failed"]!.bool, "sequence \(number)")
            XCTAssertEqual(.array(received), sequence["received"], "sequence \(number)")
        }
    }

    private func hex(_ bytes: [UInt8]) -> String {
        bytes.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    private func bytes(_ hex: String) -> [UInt8] {
        let digits = hex.utf8.map { UInt8(JSONByte.hexValue($0)!) }
        return stride(from: 0, to: digits.count, by: 2).map { digits[$0] << 4 | digits[$0 + 1] }
    }
}
