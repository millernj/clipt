import Foundation
import Testing
import ClipCore

@Suite struct PasteTests {
    @Test func payloadReturnsCapturedContentWithSelfMarker() async throws {
        let f = try Fixture()
        let rtf = #"{\rtf1 {\b bold}}"#
        let id = try await f.captureRich("bold", rtf: rtf)

        let payload = try await f.history.pasteboardPayload(for: id, plainText: false)

        #expect(payload == [.string: Data("bold".utf8), .rtf: Data(rtf.utf8), .cliptSelf: Data()])
    }

    @Test func plainTextPayloadStripsFormatting() async throws {
        let f = try Fixture()
        let id = try await f.captureRich("bold", rtf: #"{\rtf1 {\b bold}}"#)

        let payload = try await f.history.pasteboardPayload(for: id, plainText: true)

        #expect(payload == [.string: Data("bold".utf8), .cliptSelf: Data()])
    }

    @Test func pastingMovesItemToTop() async throws {
        let f = try Fixture()
        let old = try await f.capture("old")
        f.clock.advance(by: 5)
        _ = try await f.capture("new")
        f.clock.advance(by: 5)

        _ = try await f.history.pasteboardPayload(for: old, plainText: false)

        let items = try await f.history.recent()
        #expect(items.map(\.preview) == ["old", "new"])
        #expect(items[0].lastUsedAt == f.clock.now)
    }

    @Test func ownPlainTextPasteIsNotCapturedAsNewItem() async throws {
        let f = try Fixture()
        let id = try await f.captureRich("bold", rtf: #"{\rtf1 {\b bold}}"#)
        let payload = try await f.history.pasteboardPayload(for: id, plainText: true)

        // The poller then sees what clipt just wrote.
        let result = try await f.history.ingest(PasteboardSnapshot(
            representations: payload, sourceBundleID: "com.apple.TextEdit"))

        #expect(result == .movedToTop(id))
        #expect(try await f.history.recent().map(\.id) == [id])
    }
}
