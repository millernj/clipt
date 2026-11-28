import Foundation
import Testing
import ClipCore

@Suite struct PersistenceTests {
    @Test func historySurvivesReopeningTheStore() async throws {
        let f = try Fixture()
        let png = try makeImage(width: 2, height: 2, type: .png)
        let text = try await f.capture("still here")
        try await f.history.pin(text)
        let image = try #require(try await f.history.ingest(
            PasteboardSnapshot(representations: [.png: png], sourceBundleID: nil)).capturedID)

        let reopened = ClipHistory(store: try GRDBClipStore(directory: f.directory), now: { f.clock.now })

        #expect(try await reopened.recent() == (try await f.history.recent()))
        #expect(try await reopened.search("still").map(\.id) == [text])
        #expect(try await reopened.pasteboardPayload(for: image, plainText: false)[.png] == png)
    }
}
