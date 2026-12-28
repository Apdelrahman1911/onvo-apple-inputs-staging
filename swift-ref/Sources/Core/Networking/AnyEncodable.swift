import Foundation

/// Type-erases any `Encodable` so an `Endpoint` can carry a heterogeneous body.
/// `Encodable.encode(to:)` has no `Self`/associated-type requirements, so it is
/// callable directly on an `any Encodable` existential.
///
/// Unchecked: bodies are values that nobody changes after the endpoint is made.
struct AnyEncodable: Encodable, @unchecked Sendable {
    private let wrapped: any Encodable
    init(_ wrapped: any Encodable) { self.wrapped = wrapped }
    func encode(to encoder: Encoder) throws { try wrapped.encode(to: encoder) }
}
