import Foundation

/// The one document the web view shows: the plain game and its side of the bridge.
///
/// A bundle becomes the document that the browser player puts into its frame, built from the
/// same functions. The few additions make up for what that frame gives a game and a full-screen
/// page does not. A game with files gets a small document that loads them one by one, so that
/// a large game never has to fit into memory as a whole.
public struct GamePage: Sendable {
    public let html: String
    /// Response headers for the document. The sandbox policy gives the page an opaque origin.
    public let headers: [String: String]
    /// What the document loads from `InstalledGame.folder`. Nil when it holds the whole game.
    public let files: InstalledGame?

    public init(content: GameContent, game: PlayGame) throws {
        switch content {
        case .bundle(let bundle): try self.init(bundle: bundle, game: game)
        case .files(let files): try self.init(files: files, game: game, nonce: Self.newNonce())
        }
    }

    /// - Parameter bundle: verified bytes, either a script or an HTML export.
    public init(bundle: Data, game: PlayGame) throws {
        try self.init(bundle: bundle, game: game, nonce: Self.newNonce())
    }

    private static func newNonce() -> String { UUID().uuidString.lowercased() }

    init(files: InstalledGame, game: PlayGame, nonce: String) throws {
        html = files.isScript ? try Self.fileScript(nonce: nonce) : try Self.website(nonce: nonce)
        headers = Self.headers(for: game)
        self.files = files
    }

    init(bundle: Data, game: PlayGame, nonce: String) throws {
        var source = [UInt8](bundle)
        if source.starts(with: [0xEF, 0xBB, 0xBF]) { source.removeFirst(3) }
        guard !source.isEmpty else { throw PlayError("missing") }

        let export = Array("ONVO-HTML/1\n".utf8)
        let page = source.starts(with: export)
            ? try Self.export(source.dropFirst(export.count), nonce: nonce)
            : try Self.script(source, nonce: nonce)
        html = String(decoding: page, as: UTF8.self)
        headers = Self.headers(for: game)
        files = nil
    }

    private static func headers(for game: PlayGame) -> [String: String] {
        [
            "Content-Type": "text/html; charset=utf-8",
            "Content-Security-Policy": game.pointerLock ? "sandbox allow-scripts allow-pointer-lock" : "sandbox allow-scripts",
            "Referrer-Policy": "no-referrer",
            "X-Content-Type-Options": "nosniff",
            "Cache-Control": "no-store",
        ]
    }

    // MARK: Documents with files

    /// The same rules as for a script that lies in the page, which has no files besides itself.
    private static func fileScript(nonce: String) throws -> String {
        let policy = "default-src 'none'; script-src 'nonce-\(nonce)'; style-src 'unsafe-inline'; img-src data:; "
            + "connect-src 'none'; base-uri 'none'; form-action 'none'"
        // Without `crossorigin` the page would not learn what went wrong in the script.
        return try head(policy: policy, nonce: nonce) + "<body style=\"margin:0;overflow:hidden\">"
            + "<script nonce=\"\(nonce)\" crossorigin src=\"\(InstalledGame.folder.absoluteString)game.js\"></script>"
            + "<script nonce=\"\(nonce)\">(\(resource("bridge")))(OnvoGame.mount);</script>"
    }

    /// A website that finds its files by their own relative addresses.
    private static func website(nonce: String) throws -> String {
        let folder = InstalledGame.folder.absoluteString
        let own = "blob: data: \(folder)"
        let policy = "default-src 'none'; base-uri \(folder); form-action 'none'; "
            + "script-src 'unsafe-inline' 'wasm-unsafe-eval' \(own); style-src 'unsafe-inline' \(own); "
            + "connect-src \(own); img-src \(own); font-src \(own); media-src \(own); worker-src blob:"
        return try head(policy: policy, nonce: nonce) + "<base href=\"\(folder)\"><style>body{margin:0}</style>"
            + "<script>(\(resource("files")))(\(resource("bridge")));</script>"
    }

    // MARK: Documents of bundles

    /// A script that defines `OnvoGame.mount`. Only this script may run, and it has no network.
    private static func script(_ source: [UInt8], nonce: String) throws -> [UInt8] {
        let policy = "default-src 'none'; script-src 'nonce-\(nonce)'; style-src 'unsafe-inline'; img-src data:; "
            + "connect-src 'none'; base-uri 'none'; form-action 'none'"
        var code = source
        code += try "\n;(\(resource("bridge")))(OnvoGame.mount);".utf8
        var page = Array((head(policy: policy, nonce: nonce)
            + "<body style=\"margin:0;overflow:hidden\"><script nonce=\"\(nonce)\">").utf8)
        page += keepingScriptOpen(code)
        page += "</script>".utf8
        return page
    }

    /// An exported site with its files inside, as servers sent it before games had archives.
    private static func export(_ source: ArraySlice<UInt8>, nonce: String) throws -> [UInt8] {
        let policy = "default-src 'none'; base-uri 'none'; form-action 'none'; "
            + "script-src 'unsafe-inline' 'wasm-unsafe-eval' blob: data:; style-src 'unsafe-inline' blob: data:; "
            + "connect-src blob: data:; img-src blob: data:; font-src blob: data:; media-src blob: data:; worker-src blob:"
        var code = try Array("(\(resource("boot")))(JSON.parse(".utf8)
        code += quoted(source)
        code += try "),\(resource("bridge")));".utf8
        var page = Array((head(policy: policy, nonce: nonce) + "<style>body{margin:0}</style><script>").utf8)
        page += keepingScriptOpen(code)
        page += "</script>".utf8
        return page
    }

    /// Inside a frame, a game's own viewport tag means nothing and text keeps its size. At the top
    /// level of a phone both would change the layout, so the page keeps the one viewport of the player.
    private static func head(policy: String, nonce: String) -> String {
        "<!doctype html><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1, "
            + "maximum-scale=1, user-scalable=no, viewport-fit=cover\">"
            + "<meta http-equiv=\"Content-Security-Policy\" content=\"\(policy)\">"
            + "<style>html{-webkit-text-size-adjust:100%;text-size-adjust:100%}</style>"
            + "<script nonce=\"\(nonce)\">\(viewportGuard)</script>"
    }

    static let viewportGuard = "(()=>{const{content}=document.querySelector('meta[name=viewport]');"
        + "new MutationObserver(records=>{for(const{addedNodes}of records)for(const node of addedNodes)"
        + "if(node.localName==='meta'&&/^viewport$/i.test(node.name)&&node.content!==content)node.content=content;"
        + "}).observe(document.head,{childList:true})})()"

    // MARK: Text

    /// `</script` would end the element early. Written with a backslash it means the same in JavaScript.
    private static func keepingScriptOpen(_ code: [UInt8]) -> [UInt8] {
        let tag = Array("</script".utf8)
        var output: [UInt8] = []
        output.reserveCapacity(code.count + 64)
        var copied = 0
        code.withUnsafeBufferPointer { bytes in
            var index = 0
            while index + tag.count <= bytes.count {
                // Setting bit 5 lowercases ASCII letters. `<` and `/` have it already.
                guard bytes[index] == tag[0], bytes[index + 1] == tag[1],
                      (2 ..< tag.count).allSatisfy({ bytes[index + $0] | 0x20 == tag[$0] }) else {
                    index += 1
                    continue
                }
                output += bytes[copied ..< index]
                output += "<\\/script".utf8
                index += tag.count
                copied = index
            }
            output += bytes[copied...]
        }
        return output
    }

    /// `JSON.stringify` of the text, with `<` escaped so that no markup inside it can matter.
    private static func quoted(_ text: ArraySlice<UInt8>) -> [UInt8] {
        var output: [UInt8] = []
        output.reserveCapacity(text.count + text.count / 16 + 2)
        output.append(JSONByte.quote)
        text.withUnsafeBufferPointer { bytes in
            for byte in bytes {
                if byte == UInt8(ascii: "<") {
                    JSONString.appendUnit(UInt16(byte), to: &output)
                } else {
                    JSONString.appendEscaped(byte, to: &output)
                }
            }
        }
        output.append(JSONByte.quote)
        return output
    }

    private static func resource(_ name: String) throws -> String {
        guard let url = Bundle.onvoPlay.url(forResource: name, withExtension: "js") else { throw PlayError("missing") }
        return try String(contentsOf: url, encoding: .utf8)
    }
}

extension Bundle {
    /// The package's own resources, also for its tests, which have a `Bundle.module` of their own.
    static var onvoPlay: Bundle { .module }
}
