import Foundation
import Testing
import ClipCore

@Suite struct RetentionTests {
    @Test func countLimitDropsOldestUnpinnedItemsAndTheirFiles() async throws {
        let f = try Fixture(settings: ClipSettings(historyLimit: 2))
        let pinned = try await f.capture("pinned")
        try await f.history.pin(pinned)
        f.clock.advance(by: 1)
        _ = try await f.history.ingest(PasteboardSnapshot(
            representations: [.png: try makeImage(width: 2, height: 2, type: .png)], sourceBundleID: nil))
        f.clock.advance(by: 1)
        _ = try await f.capture("b"); f.clock.advance(by: 1)
        _ = try await f.capture("c")

        #expect(try await f.history.recent().map(\.preview) == ["pinned", "c", "b"])
        #expect(try f.blobFiles().isEmpty)
    }

    @Test func ageLimitExpiresUnpinnedItemsNotUsedRecently() async throws {
        let f = try Fixture(settings: ClipSettings(maxAge: 60))
        let pinnedOld = try await f.capture("pinned old")
        try await f.history.pin(pinnedOld)
        _ = try await f.capture("old")
        _ = try await f.capture("reused")
        f.clock.advance(by: 50)
        _ = try await f.history.ingest(.text("reused"))  // copied again: its age restarts
        f.clock.advance(by: 11)

        try await f.history.prune()

        #expect(try await f.history.recent().map(\.preview) == ["pinned old", "reused"])
    }

    @Test func loweringTheLimitPrunesImmediately() async throws {
        let f = try Fixture()
        _ = try await f.capture("a"); f.clock.advance(by: 1)
        _ = try await f.capture("b"); f.clock.advance(by: 1)
        _ = try await f.capture("c")

        try await f.history.update(settings: ClipSettings(historyLimit: 1))

        #expect(try await f.history.recent().map(\.preview) == ["c"])
    }
}
