import Foundation
import Testing
import ClipCore

@Suite struct SearchTests {
    func seeded() async throws -> Fixture {
        let f = try Fixture()
        let relay = try await f.capture("Relay config"); f.clock.advance(by: 1)
        _ = try await f.capture("release notes for v2"); f.clock.advance(by: 1)
        _ = try await f.capture("git rebase -i HEAD~3"); f.clock.advance(by: 1)
        _ = try await f.capture("unrelated text"); f.clock.advance(by: 1)
        try await f.history.pin(relay)
        return f
    }

    @Test func matchesWordPrefixesWithPinnedFirst() async throws {
        let f = try await seeded()

        let results = try await f.history.search("rel")

        #expect(results.map(\.preview) == ["Relay config", "release notes for v2"])
    }

    @Test func everyWordMustMatch() async throws {
        let f = try await seeded()

        #expect(try await f.history.search("git reb").map(\.preview) == ["git rebase -i HEAD~3"])
        #expect(try await f.history.search("git notes").isEmpty)
    }

    @Test func blankQueryReturnsRecentHistory() async throws {
        let f = try await seeded()

        #expect(try await f.history.search("  ") == (try await f.history.recent()))
    }

    @Test func punctuationInQueryIsSafe() async throws {
        let f = try await seeded()

        #expect(try await f.history.search(#"HEAD~3 "quote* (paren"#).isEmpty)
        #expect(try await f.history.search("HEAD~").map(\.preview) == ["git rebase -i HEAD~3"])
    }
}
