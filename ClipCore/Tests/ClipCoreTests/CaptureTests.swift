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
}
