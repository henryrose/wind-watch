import Foundation
import Testing
@testable import WindCore

/// text-to-sail-subscribe 1/1: the iPhone's Text to Sail strings are the web page's, word for word. The page is read
/// from the test resource `text2sail-index.html` (tools/sync-t2s-copy.sh copies it); `pageCopyIsCurrent` fails when
/// that copy is older than web/text2sail/index.html.
struct TextToSailCopyTests {
    typealias T = Copy.TextToSail

    static func page() throws -> String {
        let url = try #require(Bundle.module.url(forResource: "text2sail-index", withExtension: "html"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Text of every element matching `open` … `close`, tags stripped and entities decoded.
    static func texts(_ html: String, open: String, close: String) -> [String] {
        var out: [String] = []
        var rest = html[...]
        while let o = rest.range(of: open) {
            guard let c = rest[o.upperBound...].range(of: close) else { break }
            out.append(plain(String(rest[o.upperBound..<c.lowerBound])))
            rest = rest[c.upperBound...]
        }
        return out
    }

    static func plain(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&#x27;", with: "'").replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    @Test func pageCopyIsCurrent() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../").standardized
        let web = try String(contentsOf: repo.appendingPathComponent("web/text2sail/index.html"), encoding: .utf8)
        #expect(web == (try Self.page()), "run tools/sync-t2s-copy.sh, then fix Copy.TextToSail")
    }

    @Test func finePrintMatchesWeb() throws {
        #expect(Self.texts(try Self.page(), open: "<p class=\"fine\">", close: "</p>") == [T.fine])
    }

    @Test func stepsMatchWeb() throws {
        let html = try Self.page()
        let block = try #require(html.range(of: "<ol class=\"steps\">").flatMap { o in html[o.upperBound...].range(of: "</ol>").map { String(html[o.upperBound..<$0.lowerBound]) } })
        #expect(Self.texts(block, open: "<h3>", close: "</h3>") == T.steps.map(\.title))
        #expect(Self.texts(block, open: "<p>", close: "</p>") == T.steps.map(\.body))
    }

    @Test func headlineLedeReceiveAndNumberMatchWeb() throws {
        let html = try Self.page()
        #expect(Self.texts(html, open: "<p class=\"lede\">", close: "</p>") == [T.lede])
        #expect(html.contains("</span>\(T.headline)</h1>"))
        #expect(Self.texts(html, open: "<a class=\"number\" href=\"sms:\(T.number)?&amp;body=SAIL\">", close: "</a>") == [T.numberDisplay])
        let ul = try #require(html.range(of: "<h2>\(T.receiveTitle)</h2>").flatMap { o in html[o.upperBound...].range(of: "</ul>").map { String(html[o.upperBound..<$0.lowerBound]) } })
        #expect(Self.texts(ul, open: "<li>", close: "</li>") == T.receive.map { $0.lead + $0.rest })
        #expect(Self.texts(ul, open: "<strong>", close: "</strong>") == T.receive.map(\.lead))
        #expect(html.contains("<p>\(T.receiveNote)</p>"))
        #expect(html.contains("<h2>\(T.stepsTitle)</h2>"))
        #expect(html.contains("<a href=\"terms.html#commands\">\(T.allCommands)</a>"))
    }

    @Test func smsURLHasTheBodyAfterTheNumber() {
        #expect(T.smsURL().absoluteString == "sms:+18773606751&body=SAIL")
        #expect(T.smsURL(body: "SAIL J7").absoluteString == "sms:+18773606751&body=SAIL%20J7")
        #expect(T.button == "Text SAIL to (877) 360-6751")
    }
}
