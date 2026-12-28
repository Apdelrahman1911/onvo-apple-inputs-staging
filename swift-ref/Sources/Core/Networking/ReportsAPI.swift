import Foundation

struct ReportsAPI: Sendable {
    let client: APIClient

    enum Target: String, Encodable, Sendable { case message, user, story, post }

    @discardableResult
    func submit(targetType: Target, targetId: String, reason: String? = nil, note: String? = nil) async throws -> Bool {
        struct Body: Encodable { let target_type: Target; let target_id: Int; let reason: String?; let note: String? }
        let answer: ReportedResponse = try await client.request(.post("reports", body: Body(
            target_type: targetType, target_id: try targetId.wireID(), reason: reason, note: note)))
        return answer.reported
    }
}
