import Foundation
import Testing
import ClipCore

@Suite struct CaptureTests {
    @Test func capturesPlainTextCopy() async throws {
        let f = try Fixture()

        let result = try await f.history.ingest(.text("hello world"))

        let items = try await f.history.recent()
        #expect(items.count == 1)
        let item = try #require(items.first)
        #expect(result == .captured(item.id))
        #expect(item.kind == .text)
        #expect(item.preview == "hello world")
        #expect(item.sourceBundleID == "com.apple.TextEdit")
        #expect(item.createdAt == f.clock.now)
        #expect(item.isPinned == false)
    }

    @Test func storesOnlyWhitelistedTypes() async throws {
        let f = try Fixture()
        guard case .captured(let id) = try await f.history.ingest(PasteboardSnapshot(
            representations: [
                .string: Data("hi".utf8),
                PasteboardType("com.apple.notes.richtext"): Data([1, 2, 3]),
            ],
            sourceBundleID: "com.apple.Notes"))
        else { Issue.record("not captured"); return }

        let payload = try await f.history.pasteboardPayload(for: id, plainText: false)

        #expect(payload == [.string: Data("hi".utf8), .cliptSelf: Data()])
    }

    @Test func skipsCopyWithNothingWhitelisted() async throws {
        let f = try Fixture()

        let result = try await f.history.ingest(PasteboardSnapshot(
            representations: [PasteboardType("com.example.private"): Data([1])],
            sourceBundleID: "com.example"))

        #expect(result == .skipped(.empty))
        #expect(try await f.history.recent().isEmpty)
    }

    @Test(arguments: [
        ([PasteboardType.string: Data("plain".utf8)], ClipKind.text),
        ([.string: Data("bold".utf8), .rtf: Data("{\\rtf1 bold}".utf8)], .richText),
        ([.string: Data("link".utf8), .html: Data("<b>link</b>".utf8)], .richText),
        ([.png: Data([0x89, 0x50, 0x4E, 0x47])], .image),
        ([.fileURL: Data("file:///Users/me/report.pdf".utf8), .string: Data("report.pdf".utf8)], .file),
    ])
    func classifiesKind(representations: [PasteboardType: Data], expected: ClipKind) async throws {
        let f = try Fixture()

        try await f.history.ingest(PasteboardSnapshot(representations: representations, sourceBundleID: nil))

        #expect(try await f.history.recent().first?.kind == expected)
    }

    @Test func previewIsFirst200CharactersButFullTextIsKept() async throws {
        let f = try Fixture()
        let long = String(repeating: "é", count: 150) + String(repeating: "z", count: 150)

        let id = try await f.capture(long)

        let item = try #require(try await f.history.recent().first)
        #expect(item.preview == String(repeating: "é", count: 150) + String(repeating: "z", count: 50))
        #expect(try await f.history.pasteboardPayload(for: id, plainText: true)[.string] == Data(long.utf8))
    }

    @Test(arguments: [
        (PasteboardType.rtf, #"{\rtf1\ansi {\b Quarterly} report draft}"#, "Quarterly report draft"),
        (PasteboardType.html, "<p>Quarterly <b>report</b> &amp; draft</p>", "Quarterly report & draft"),
    ])
    func richTextWithoutPlainStringGetsPreviewAndIsSearchable(
        type: PasteboardType, source: String, expectedText: String
    ) async throws {
        let f = try Fixture()

        let id = try #require(try await f.history.ingest(PasteboardSnapshot(
            representations: [type: Data(source.utf8)], sourceBundleID: nil)).capturedID)

        #expect(try await f.history.recent().first?.preview == expectedText)
        #expect(try await f.history.search("quart").map(\.id) == [id])
    }

    @Test func extractsTextFromRealWorldRTF() async throws {
        // Produced by `textutil -convert rtf` on macOS.
        let rtf = #"""
            {\rtf1\ansi\ansicpg1252\cocoartf2908
            \cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica-Light;}
            {\colortbl;\red255\green255\blue255;}
            {\*\expandedcolortbl;;}
            \pard\tx560\tx1120\tx1680\tx2240\tx2800\tx3360\tx3920\tx4480\tx5040\tx5600\tx6160\tx6720\pardirnatural\partightenfactor0

            \f0\fs24 \cf0 Caf\'e9 r\'e9sum\'e9 \'97 na\'efve \'93quotes\'94 \uc0\u26085 \u26412 \u35486  \u55356 \u57225 \
            Second line	with tab}
            """#
        let f = try Fixture()

        try await f.history.ingest(PasteboardSnapshot(representations: [.rtf: Data(rtf.utf8)], sourceBundleID: nil))

        let preview = try await f.history.recent().first?.preview
        #expect(preview == "Café résumé — naïve “quotes” 日本語 🎉\nSecond line\twith tab")
    }

    @Test func dropsFallbackCharactersAfterUnicodeEscapes() async throws {
        // Word-style \uc1: each \uN is followed by one fallback character.
        let rtf = #"{\rtf1\ansi\uc1 en dash \u8211\'96 and smile \u9786?}"#
        let f = try Fixture()

        try await f.history.ingest(PasteboardSnapshot(representations: [.rtf: Data(rtf.utf8)], sourceBundleID: nil))

        let preview = try await f.history.recent().first?.preview
        #expect(preview == "en dash \u{2013} and smile \u{263A}")
    }

    @Test func fileCopyWithoutTextUsesFileNameForPreviewAndSearch() async throws {
        let f = try Fixture()

        let id = try #require(try await f.history.ingest(PasteboardSnapshot(
            representations: [.fileURL: Data("file:///Users/me/Documents/Quarterly%20Report.pdf".utf8)],
            sourceBundleID: "com.apple.finder")).capturedID)

        #expect(try await f.history.recent().first?.preview == "Quarterly Report.pdf")
        #expect(try await f.history.search("quarterly").map(\.id) == [id])
    }
}
