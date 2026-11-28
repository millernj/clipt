import Foundation
import Testing
import ClipCore

@Suite struct ManageTests {
    /// Captures "a", "b", "c" one second apart; "c" is newest.
    func threeItems(_ f: Fixture) async throws -> (a: ClipItem.ID, b: ClipItem.ID, c: ClipItem.ID) {
        let a = try await f.capture("a"); f.clock.advance(by: 1)
        let b = try await f.capture("b"); f.clock.advance(by: 1)
        let c = try await f.capture("c"); f.clock.advance(by: 1)
        return (a, b, c)
    }

    @Test func pinnedItemsComeFirstAndUnpinRestoresOrder() async throws {
        let f = try Fixture()
        let ids = try await threeItems(f)

        try await f.history.pin(ids.a)
        let pinned = try await f.history.recent()
        #expect(pinned.map(\.preview) == ["a", "c", "b"])
        #expect(pinned[0].isPinned)

        try await f.history.unpin(ids.a)
        #expect(try await f.history.recent().map(\.preview) == ["c", "b", "a"])
    }

    @Test func deleteRemovesItemAndItsFiles() async throws {
        let f = try Fixture()
        let keep = try await f.capture("keep")
        let image = try #require(try await f.history.ingest(PasteboardSnapshot(
            representations: [.png: try makeImage(width: 2, height: 2, type: .png)],
            sourceBundleID: nil)).capturedID)

        try await f.history.delete(image)

        #expect(try await f.history.recent().map(\.id) == [keep])
        #expect(try f.blobFiles().isEmpty)
        await #expect(throws: ClipError.notFound(image)) {
            try await f.history.pasteboardPayload(for: image, plainText: false)
        }
    }

    @Test func clearKeepsPinnedItems() async throws {
        let f = try Fixture()
        let ids = try await threeItems(f)
        try await f.history.pin(ids.b)

        try await f.history.clear(keepingPinned: true)

        #expect(try await f.history.recent().map(\.id) == [ids.b])
    }

    @Test func clearCanRemoveEverything() async throws {
        let f = try Fixture()
        let ids = try await threeItems(f)
        try await f.history.pin(ids.b)

        try await f.history.clear(keepingPinned: false)

        #expect(try await f.history.recent().isEmpty)
    }
}
