import Foundation

/// Type-erases any `Encodable` so an `Endpoint` can carry a heterogeneous body.
/// `Encodable.encode(to:)` has no `Self`/associated-type requirements, so it is
/// callable directly on an `any Encodable` existential.
struct AnyEncodable: Encodable {
    private let wrapped: any Encodable
    init(_ wrapped: any Encodable) { self.wrapped = wrapped }
    func encode(to encoder: Encoder) throws { try wrapped.encode(to: encoder) }
}

extension Encodable {
    var erased: AnyEncodable { AnyEncodable(self) }
}
