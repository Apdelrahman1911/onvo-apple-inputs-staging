import WebKit
import OnvoPlay

/// How a finished document gets into the web view. The document needs response headers for
/// its sandbox, so an HTML string alone is not enough.
struct GamePageLoader {
    /// The address the page believes it has. No other document may load.
    let documentURL: URL
    /// Runs before the web view exists, because WebKit copies its configuration.
    let prepare: @MainActor (WKWebViewConfiguration, GamePage, GameTraffic) -> Void
    let load: @MainActor (WKWebView, GamePage) -> Void

    /// A game that is one text can load both ways, and `GameHostTests` holds them to the same
    /// rules. A game with files only starts when its page comes from the same place as the files.
    static func standard(for page: GamePage) -> GamePageLoader {
        page.files == nil ? .simulatedResponse : .schemeHandler
    }

    /// Hands WebKit the page as if a server had sent it. Nothing touches the network, and
    /// the page counts as a secure context like in the browser.
    static let simulatedResponse: GamePageLoader = {
        // Never resolves (RFC 6761), so even a leaked request goes nowhere.
        let url = URL(string: "https://game.invalid/")!
        return GamePageLoader(documentURL: url, prepare: { _, _, _ in }, load: { webView, page in
            guard let response = page.response(from: url) else { return }
            webView.loadSimulatedRequest(URLRequest(url: url), response: response, responseData: Data(page.html.utf8))
        })
    }()

    /// Answers a scheme of the app's own.
    static let schemeHandler = GamePageLoader(documentURL: InstalledGame.folder, prepare: { configuration, page, traffic in
        configuration.serve(page, counting: traffic)
    }, load: { webView, _ in
        webView.load(URLRequest(url: InstalledGame.folder))
    })
}

/// The files a page is getting from the device. WebKit does not tell scripts about them.
@MainActor
final class GameTraffic {
    private var open = 0
    private var last: ContinuousClock.Instant?

    /// Nothing is on its way, and nothing was a moment ago.
    var isCalm: Bool { open == 0 && last.map { $0.duration(to: .now) > .milliseconds(300) } ?? true }

    func began() { open += 1 }

    func ended() {
        open -= 1
        last = .now
    }
}

private extension WKWebViewConfiguration {
    func serve(_ page: GamePage, counting traffic: GameTraffic) {
        setURLSchemeHandler(GamePageServer(page, traffic), forURLScheme: InstalledGame.folder.scheme ?? "")
    }
}

/// Serves one page, once, and the files of its game as often as it asks. There is nothing
/// else behind this scheme, and no other web view knows it.
@MainActor
private final class GamePageServer: NSObject, WKURLSchemeHandler {
    private var page: GamePage?
    private let files: InstalledGame?
    private let traffic: GameTraffic
    private var answers: [ObjectIdentifier: Task<Void, Never>] = [:]

    init(_ page: GamePage, _ traffic: GameTraffic) {
        self.page = page
        self.traffic = traffic
        files = page.files
    }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url else { return task.didFailWithError(URLError(.badURL)) }
        if url == InstalledGame.folder, let page, let response = page.response(from: url) {
            self.page = nil
            task.didReceive(response)
            task.didReceive(Data(page.html.utf8))
            return task.didFinish()
        }
        guard ["GET", "HEAD"].contains(task.request.httpMethod ?? "GET"),
              let answer = files?.answer(to: url, range: task.request.value(forHTTPHeaderField: "Range")),
              let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: "HTTP/1.1", headerFields: answer.headers)
        else { return task.didFailWithError(URLError(.fileDoesNotExist)) }

        task.didReceive(response)
        let id = ObjectIdentifier(task)
        traffic.began()
        answers[id] = Task { [weak self, traffic] in
            await Self.send(answer, to: task)
            traffic.ended()
            // The task is still in use here, so no other one can have its identifier yet.
            if !Task.isCancelled { self?.answers[id] = nil }
        }
    }

    /// WebKit raises an exception when a stopped task gets anything more. It stops tasks on the
    /// main thread, so what is true after a suspension stays true until the next one.
    private static func send(_ answer: GameFileAnswer, to task: any WKURLSchemeTask) async {
        var sent = task.request.httpMethod == "HEAD" ? answer.count : 0
        do {
            while sent < answer.count {
                let chunk = try await answer.chunk(after: sent)
                guard !Task.isCancelled else { return }
                task.didReceive(chunk)
                sent += chunk.count
            }
            if !Task.isCancelled { task.didFinish() }
        } catch {
            if !Task.isCancelled { task.didFailWithError(URLError(.cannotOpenFile)) }
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
        answers.removeValue(forKey: ObjectIdentifier(task))?.cancel()
    }
}

private extension GamePage {
    func response(from url: URL) -> HTTPURLResponse? {
        HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)
    }
}
