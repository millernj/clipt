import Foundation
import Testing
import ClipCore

@Suite struct ObservationTests {
    @Test func notifiesObserversWhenHistoryChanges() async throws {
        let f = try Fixture()
        let changes = await f.history.changes()
        var iterator = changes.makeAsyncIterator()

        let id = try await f.capture("a")
        #expect(await iterator.next() != nil)

        try await f.history.pin(id)
        #expect(await iterator.next() != nil)

        try await f.history.delete(id)
        #expect(await iterator.next() != nil)
    }
}
