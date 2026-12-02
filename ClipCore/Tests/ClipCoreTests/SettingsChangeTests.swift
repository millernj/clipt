import Foundation
import Testing
import ClipCore

/// Settings edited in the settings window reach `ClipHistory` through
/// `update(settings:)` and apply without a restart.
@Suite struct SettingsChangeTests {
    @Test func turningOnAnAgeLimitPrunesUnpinnedItemsImmediately() async throws {
        let f = try Fixture()
        let pinned = try await f.capture("pinned old")
        try await f.history.pin(pinned)
        _ = try await f.capture("old")
        f.clock.advance(by: 120)
        _ = try await f.capture("new")

        try await f.history.update(settings: ClipSettings(maxAge: 60))

        #expect(try await f.history.recent().map(\.preview) == ["pinned old", "new"])
    }

    @Test func loweringTheHistoryLimitNeverPrunesPinnedItems() async throws {
        let f = try Fixture()
        let a = try await f.capture("a"); f.clock.advance(by: 1)
        let b = try await f.capture("b"); f.clock.advance(by: 1)
        _ = try await f.capture("c"); f.clock.advance(by: 1)
        _ = try await f.capture("d")
        try await f.history.pin(a)
        try await f.history.pin(b)

        try await f.history.update(settings: ClipSettings(historyLimit: 1))

        #expect(try await f.history.recent().map(\.preview) == ["b", "a", "d"])
    }

    @Test func removingAnAppFromTheIgnoredListResumesCapture() async throws {
        let f = try Fixture(settings: ClipSettings(ignoredBundleIDs: ["com.example.vault"]))
        #expect(try await f.history.ingest(.text("first", from: "com.example.vault")) == .skipped(.ignoredApp))

        try await f.history.update(settings: ClipSettings(ignoredBundleIDs: []))

        #expect(try await f.history.ingest(.text("second", from: "com.example.vault")).capturedID != nil)
        #expect(try await f.history.recent().map(\.preview) == ["second"])
    }

    @Test func turningOffTheConcealedToggleRecordsMarkedCopies() async throws {
        let f = try Fixture()
        let marked = PasteboardSnapshot(
            representations: [.string: Data("token".utf8), .transient: Data()], sourceBundleID: "com.example")
        #expect(try await f.history.ingest(marked) == .skipped(.transient))

        try await f.history.update(settings: ClipSettings(skipConcealedAndTransient: false))

        #expect(try await f.history.ingest(marked).capturedID != nil)
    }

    @Test func loweringTheSizeCapSkipsLargerCopies() async throws {
        let f = try Fixture()

        try await f.history.update(settings: ClipSettings(sizeCap: 10))

        #expect(try await f.history.ingest(.text("eleven char")) == .skipped(.overSizeCap))
        #expect(try await f.history.ingest(.text("ten chars!")).capturedID != nil)
    }
}
