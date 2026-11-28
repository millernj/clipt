import Foundation
import Testing
import ClipCore

@Suite struct ContentTests {
    @Test func contentReturnsFullTextAndDataWithoutReordering() async throws {
        let f = try Fixture()
        let long = String(repeating: "word ", count: 100)
        let rich = try await f.captureRich(long, rtf: #"{\rtf1 word}"#)
        f.clock.advance(by: 5)
        _ = try await f.capture("newer")
        let before = try await f.history.recent()

        let content = try await f.history.content(of: rich)

        #expect(content.text == long)
        #expect(content.representations == [.string: Data(long.utf8), .rtf: Data(#"{\rtf1 word}"#.utf8)])
        #expect(try await f.history.recent() == before)
    }

    @Test func contentTextComesFromRTFWhenThereIsNoPlainString() async throws {
        let f = try Fixture()
        let id = try #require(try await f.history.ingest(PasteboardSnapshot(
            representations: [.rtf: Data(#"{\rtf1 {\b Hello} there}"#.utf8)], sourceBundleID: nil)).capturedID)

        #expect(try await f.history.content(of: id).text == "Hello there")
    }

    @Test func contentOfMissingItemThrows() async throws {
        let f = try Fixture()

        await #expect(throws: ClipError.notFound(42)) {
            try await f.history.content(of: 42)
        }
    }
}
