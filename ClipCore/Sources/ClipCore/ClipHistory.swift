import CryptoKit
import Foundation

/// The single entry point the app talks to: capture policy, dedup, search,
/// pinning, retention and paste-back payloads.
public actor ClipHistory {
    private let store: any ClipStore
    private let now: @Sendable () -> Date
    public private(set) var settings: ClipSettings
    /// While paused, nothing new is recorded.
    public private(set) var isPaused = false
    /// The item clipt most recently wrote to the pasteboard.
    private var lastPastedID: ClipItem.ID?
    private var observers: [UUID: AsyncStream<Void>.Continuation] = [:]

    public init(store: any ClipStore, settings: ClipSettings = ClipSettings(), now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.settings = settings
        self.now = now
    }

    /// A stream that yields whenever the contents or order of history change.
    /// Rapid changes may coalesce into one element.
    public func changes() -> AsyncStream<Void> {
        let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        observers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(id) }
        }
        return stream
    }

    private func removeObserver(_ id: UUID) {
        observers[id] = nil
    }

    private func notify() {
        for continuation in observers.values { continuation.yield() }
    }

    /// Replaces the settings and applies the new retention limits right away.
    public func update(settings: ClipSettings) throws {
        self.settings = settings
        try prune()
    }

    public func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    @discardableResult
    public func ingest(_ snapshot: PasteboardSnapshot) throws -> IngestResult {
        // clipt's own write (possibly a plain-text version of the item): move, don't capture.
        if snapshot.representations[.cliptSelf] != nil, let id = lastPastedID,
           try store.representations(for: id) != nil {
            try store.touch(id, at: now())
            notify()
            return .movedToTop(id)
        }
        if let reason = skipReason(for: snapshot) { return .skipped(reason) }
        var representations = snapshot.representations.filter { PasteboardType.captured.contains($0.key) }
        guard !representations.isEmpty else { return .skipped(.empty) }
        guard representations.values.reduce(0, { $0 + $1.count }) <= settings.sizeCap else {
            return .skipped(.overSizeCap)
        }
        // Keep images as PNG only; TIFF is large and PNG pastes back everywhere.
        if let tiff = representations.removeValue(forKey: .tiff), representations[.png] == nil {
            representations[.png] = ImageConversion.png(from: tiff)
        }
        guard !representations.isEmpty else { return .skipped(.empty) }
        // A text-only copy of nothing but whitespace isn't worth keeping.
        if representations.count == 1, let data = representations[.string],
           String(decoding: data, as: UTF8.self).allSatisfy(\.isWhitespace) {
            return .skipped(.empty)
        }
        let hash = Self.hash(representations)
        if let existing = try store.itemID(withHash: hash) {
            try store.touch(existing, at: now())
            notify()
            return .movedToTop(existing)
        }
        let text = TextExtraction.text(from: representations)
        let id = try store.insert(NewClip(
            kind: Self.kind(of: representations),
            contentHash: hash,
            preview: String(text.prefix(200)),
            searchText: text,
            sourceBundleID: snapshot.sourceBundleID,
            createdAt: now(),
            representations: representations))
        try prune()
        notify()
        return .captured(id)
    }

    public func recent(limit: Int = 1_000) throws -> [ClipItem] {
        try store.recent(limit: limit)
    }

    /// Items whose text contains a word starting with every word of `query`,
    /// pinned first, then most recently used. A blank query returns `recent`.
    public func search(_ query: String, limit: Int = 1_000) throws -> [ClipItem] {
        guard !query.allSatisfy(\.isWhitespace) else { return try recent(limit: limit) }
        return try store.search(query, limit: limit)
    }

    /// Pinned items stay at the top and are never pruned or cleared.
    public func pin(_ id: ClipItem.ID) throws {
        try store.setPinned(id, true)
        notify()
    }

    public func unpin(_ id: ClipItem.ID) throws {
        try store.setPinned(id, false)
        notify()
    }

    public func delete(_ id: ClipItem.ID) throws {
        try store.delete([id])
        notify()
    }

    public func clear(keepingPinned: Bool = true) throws {
        let doomed = try store.recent(limit: .max).filter { !(keepingPinned && $0.isPinned) }
        try store.delete(doomed.map(\.id))
        notify()
    }

    /// Applies the retention limits. Pinned items are exempt.
    public func prune() throws {
        let unpinned = try store.recent(limit: .max).filter { !$0.isPinned }  // newest first
        var doomed = Array(unpinned.dropFirst(max(settings.historyLimit, 0)))
        if let maxAge = settings.maxAge {
            let cutoff = now().addingTimeInterval(-maxAge)
            doomed += unpinned.prefix(max(settings.historyLimit, 0)).filter { $0.lastUsedAt < cutoff }
        }
        try store.delete(doomed.map(\.id))
        notify()
    }

    /// The item's full content for previewing. Unlike `pasteboardPayload`, this
    /// doesn't count as using the item, so history order is unchanged.
    public func content(of id: ClipItem.ID) throws -> ClipContent {
        guard let representations = try store.representations(for: id),
              let text = try store.text(for: id)
        else { throw ClipError.notFound(id) }
        return ClipContent(
            representations: representations,
            text: text,
            formatted: representations[.html].flatMap(FormattedText.init(html:)))
    }

    /// The type→data map to write back to the pasteboard. Always includes the
    /// self-write marker so the poller doesn't capture it as a new copy.
    public func pasteboardPayload(for id: ClipItem.ID, plainText: Bool) throws -> [PasteboardType: Data] {
        guard var payload = try store.representations(for: id) else { throw ClipError.notFound(id) }
        if plainText, let string = payload[.string] {
            payload = [.string: string]
        }
        payload[.cliptSelf] = Data()
        try store.touch(id, at: now())
        notify()
        lastPastedID = id
        return payload
    }

    private func skipReason(for snapshot: PasteboardSnapshot) -> SkipReason? {
        if isPaused { return .paused }
        if settings.skipConcealedAndTransient {
            if snapshot.representations[.concealed] != nil { return .concealed }
            if snapshot.representations[.transient] != nil { return .transient }
        }
        if let source = snapshot.sourceBundleID, settings.ignoredBundleIDs.contains(source) {
            return .ignoredApp
        }
        return nil
    }

    private static func kind(of representations: [PasteboardType: Data]) -> ClipKind {
        if representations[.fileURL] != nil { return .file }
        if representations[.png] != nil { return .image }
        if representations[.rtf] != nil || representations[.html] != nil { return .richText }
        return .text
    }

    private static func hash(_ representations: [PasteboardType: Data]) -> String {
        var hasher = SHA256()
        for type in representations.keys.sorted() {
            hasher.update(data: Data(type.rawValue.utf8))
            hasher.update(data: Data([0]))
            hasher.update(data: representations[type]!)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

public enum ClipError: Error, Equatable {
    case notFound(ClipItem.ID)
}
