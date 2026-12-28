import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The two versions of Foundation declare this callback differently.
#if canImport(FoundationNetworking)
public typealias RedirectAnswer = (URLRequest?) -> Void
#else
public typealias RedirectAnswer = @Sendable (URLRequest?) -> Void
#endif

/// Redirects are answered with the redirect itself, so a credential never follows one.
public final class RedirectRefusal: NSObject, URLSessionTaskDelegate, Sendable {
    public func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                           newRequest request: URLRequest, completionHandler: @escaping RedirectAnswer) {
        completionHandler(nil)
    }
}
