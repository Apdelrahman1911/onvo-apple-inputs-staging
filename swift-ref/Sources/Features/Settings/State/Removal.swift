import Foundation

/// Takes something away on the server. When it is gone already, that is what was asked for.
@MainActor
func removing(_ request: () async throws -> Void) async throws {
    do {
        try await request()
    } catch let error as APIError where error.httpStatus == 404 {
        // Another device was faster.
    }
}
