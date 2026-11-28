import Foundation
import Synchronization
import ClipCore

/// A clock the test moves by hand.
final class TestClock: Sendable {
    private let current: Mutex<Date>

    init(_ start: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
        current = Mutex(start)
    }

    var now: Date { current.withLock { $0 } }

    func advance(by seconds: TimeInterval) {
        current.withLock { $0 = $0.addingTimeInterval(seconds) }
    }
}

/// A `ClipHistory` backed by a real GRDB store in a fresh temporary folder.
struct Fixture {
    let directory: URL
    let clock: TestClock
    let history: ClipHistory

    init(settings: ClipSettings = ClipSettings()) throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipCoreTests-\(UUID().uuidString)", isDirectory: true)
        let clock = TestClock()
        self.clock = clock
        let store = try GRDBClipStore(directory: directory)
        history = ClipHistory(store: store, settings: settings, now: { clock.now })
    }

    /// Captures a rich-text copy and returns its id, failing the test otherwise.
    func captureRich(_ string: String, rtf: String) async throws -> ClipItem.ID {
        let result = try await history.ingest(PasteboardSnapshot(
            representations: [.string: Data(string.utf8), .rtf: Data(rtf.utf8)],
            sourceBundleID: "com.apple.TextEdit"))
        guard case .captured(let id) = result else { throw FixtureError.notCaptured(result) }
        return id
    }

    /// Captures a plain-text copy and returns its id, failing the test otherwise.
    func capture(_ string: String) async throws -> ClipItem.ID {
        let result = try await history.ingest(.text(string))
        guard case .captured(let id) = result else { throw FixtureError.notCaptured(result) }
        return id
    }

    /// Files currently stored on disk for large representations.
    func blobFiles() throws -> [URL] {
        let blobs = directory.appendingPathComponent("blobs", isDirectory: true)
        guard FileManager.default.fileExists(atPath: blobs.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: blobs, includingPropertiesForKeys: nil)
    }
}

extension PasteboardSnapshot {
    static func text(_ string: String, from source: String? = "com.apple.TextEdit") -> PasteboardSnapshot {
        PasteboardSnapshot(representations: [.string: Data(string.utf8)], sourceBundleID: source)
    }
}

enum FixtureError: Error {
    case notCaptured(IngestResult)
}

extension IngestResult {
    var capturedID: ClipItem.ID? {
        if case .captured(let id) = self { id } else { nil }
    }
}
