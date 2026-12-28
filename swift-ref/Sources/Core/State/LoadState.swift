import Foundation

/// What a screen knows about one value it loads.
enum LoadState<Value> {
    case idle
    case loading
    case loaded(Value)
    case failed(APIError)

    var value: Value? {
        if case .loaded(let value) = self { return value }
        return nil
    }

    var error: APIError? {
        if case .failed(let error) = self { return error }
        return nil
    }

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    /// Call before a request. A value on screen stays there while it is refreshed.
    mutating func begin() {
        if value == nil { self = .loading }
    }

    /// Call after a request. A failed refresh keeps the last value. A cancelled first load
    /// goes back to `idle`, so that the next appearance starts again.
    mutating func finish(_ result: Result<Value, any Error>) {
        switch result {
        case .success(let value):
            self = .loaded(value)
        case .failure(let error):
            guard value == nil else { return }
            self = APIError.shown(error).map(LoadState.failed) ?? .idle
        }
    }
}

extension LoadState: Sendable where Value: Sendable {}

extension APIError {
    /// The error to show for a failed request. Nil for a cancelled one: nobody waits for it.
    static func shown(_ error: any Error) -> APIError? {
        if error is CancellationError { return nil }
        return error as? APIError ?? .transport(error)
    }
}
