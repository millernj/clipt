import Foundation
import Testing
import ClipCore

@Suite struct FormattedTextTests {
    /// Captures an HTML copy (with a plain-text twin, as browsers provide) and
    /// returns its formatted content.
    func formatted(_ html: String, plain: String = "x") async throws -> FormattedText? {
        let f = try Fixture()
        let id = try #require(try await f.history.ingest(PasteboardSnapshot(
            representations: [.html: Data(html.utf8), .string: Data(plain.utf8)],
            sourceBundleID: "com.apple.Safari")).capturedID)
        return try await f.history.content(of: id).formatted
    }

    typealias Run = FormattedText.Run
    typealias Block = FormattedText.Block

    @Test func inlineCodeIsMarkedWithinAParagraph() async throws {
        let text = try await formatted("<p>Use <code>map</code> here</p>")

        #expect(text?.blocks == [
            Block(.paragraph, runs: [Run("Use "), Run("map", style: [.code]), Run(" here")]),
        ])
    }

    @Test func plainTextCopyHasNoFormattedText() async throws {
        let f = try Fixture()
        let id = try await f.capture("just text")

        #expect(try await f.history.content(of: id).formatted == nil)
    }

    @Test func preBecomesACodeBlockThatKeepsWhitespace() async throws {
        let text = try await formatted("""
            <p>Run:</p><pre><code>if x {
                print(x)
            }</code></pre>
            """)

        #expect(text?.blocks == [
            Block(.paragraph, runs: [Run("Run:")]),
            Block(.codeBlock, runs: [Run("if x {\n    print(x)\n}")]),
        ])
    }

    @Test func emphasisAndLinks() async throws {
        let text = try await formatted(
            #"<p><b>Bold</b>, <em>italic</em>, <u>under</u> and <a href="https://example.com">a <strong>link</strong></a>.</p>"#)

        #expect(text?.blocks == [Block(.paragraph, runs: [
            Run("Bold", style: [.bold]), Run(", "), Run("italic", style: [.italic]), Run(", "),
            Run("under", style: [.underline]), Run(" and "),
            Run("a ", link: "https://example.com"), Run("link", style: [.bold], link: "https://example.com"),
            Run("."),
        ])])
    }

    @Test func listsGetMarkersAndDepth() async throws {
        let text = try await formatted("""
            <ul><li>one</li><li>two<ol start="3"><li>three</li><li>four</li></ol></li></ul>
            """)

        #expect(text?.blocks == [
            Block(.listItem(marker: "•"), runs: [Run("one")]),
            Block(.listItem(marker: "•"), runs: [Run("two")]),
            Block(.listItem(marker: "3."), runs: [Run("three")], depth: 1),
            Block(.listItem(marker: "4."), runs: [Run("four")], depth: 1),
        ])
    }

    @Test func headingsQuotesAndLineBreaks() async throws {
        let text = try await formatted("<h2>Title</h2><blockquote><p>Quoted<br>line two</p></blockquote>")

        #expect(text?.blocks == [
            Block(.heading(level: 2), runs: [Run("Title", style: [.bold])]),
            Block(.quote, runs: [Run("Quoted\nline two")]),
        ])
    }

    @Test func keepsTheFirstConcreteFontFamily() async throws {
        let text = try await formatted("""
            <span style="font-family: var(--body), 'IBM Plex Sans', system-ui, sans-serif">Plex</span>\
            <span style="font-family: var(--mono)"> unknown</span>
            """)

        #expect(text?.blocks == [Block(.paragraph, runs: [
            Run("Plex", fontFamily: "IBM Plex Sans"), Run(" unknown"),
        ])])
    }

    @Test func skipsHeadScriptsStylesAndComments() async throws {
        let text = try await formatted("""
            <html><head><title>T</title><style>p{color:red}</style></head>\
            <body><!-- note --><script>alert(1)</script><p>Visible &amp; decoded&nbsp;text</p></body></html>
            """)

        #expect(text?.blocks == [Block(.paragraph, runs: [Run("Visible & decoded\u{A0}text")])])
    }

    @Test func safariCopyWithInlineCode() async throws {
        let url = try #require(Bundle.module.url(forResource: "safari-inline-code", withExtension: "html", subdirectory: "Fixtures"))
        let text = try await formatted(try String(contentsOf: url, encoding: .utf8))

        let blocks = try #require(text?.blocks)
        #expect(blocks.count == 1)
        let runs = blocks[0].runs
        #expect(runs.filter { $0.style.contains(.code) }.map(\.text)
                == ["String?", "string | null", "guard \u{2026} else { exit }", "$0", "x => \u{2026}", "\\.id", ".map(\\.id)", ".map(x => x.id)"])
        #expect(runs.map(\.text).joined().hasPrefix("String? means \"a String or nil\", like string | null. Swift"))
        #expect(runs.first { !$0.style.contains(.code) }?.fontFamily == "IBM Plex Sans")
    }

    @Test func safariCopyWithCodeBlocks() async throws {
        let url = try #require(Bundle.module.url(forResource: "safari-code-blocks", withExtension: "html", subdirectory: "Fixtures"))
        let text = try await formatted(try String(contentsOf: url, encoding: .utf8))

        let blocks = try #require(text?.blocks)
        #expect(blocks.map(\.kind) == [.heading(level: 3), .paragraph, .codeBlock, .paragraph, .codeBlock, .paragraph])
        #expect(blocks[0].runs == [Run("Optionals and ", style: [.bold]), Run("guard", style: [.bold, .code])])
        #expect(blocks[2].runs.map(\.text).joined() == """
            guard var payload =
                try store.representations(for: id)
            else { throw ClipError.notFound(id) }

            let text = representations[.string]
              .flatMap { String(data: $0,
                                encoding: .utf8) } ?? ""
            """)
        #expect(blocks[3].runs.map(\.text).joined() == "TYPESCRIPT")
    }
}
