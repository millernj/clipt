import Foundation
import Testing
import ClipCore

@Suite struct DedupTests {
    @Test func copyingExistingContentMovesItToTop() async throws {
        let f = try Fixture()
        guard case .captured(let first) = try await f.history.ingest(.text("alpha")) else {
            Issue.record("not captured"); return
        }
        f.clock.advance(by: 10)
        try await f.history.ingest(.text("beta"))
        f.clock.advance(by: 10)

        let result = try await f.history.ingest(.text("alpha", from: "com.apple.Safari"))

        #expect(result == .movedToTop(first))
        let items = try await f.history.recent()
        #expect(items.map(\.preview) == ["alpha", "beta"])
        #expect(items[0].lastUsedAt == f.clock.now)
        #expect(items[0].createdAt == f.clock.now.addingTimeInterval(-20))
    }
}
