import Foundation

/// A new item for the store to persist.
public struct NewClip: Sendable {
    public var kind: ClipKind
    public var contentHash: String
    public var preview: String
    public var searchText: String
    public var sourceBundleID: String?
    public var createdAt: Date
    public var representations: [PasteboardType: Data]
}

/// Persistence for clipboard history. `ClipHistory` owns all policy; a store only
/// saves, finds and removes. v1 ships `GRDBClipStore`; v2 can swap in SQLCipher.
public protocol ClipStore: Sendable {
    func insert(_ clip: NewClip) throws -> ClipItem.ID
    /// Pinned first, then most recently used first.
    func recent(limit: Int) throws -> [ClipItem]
    /// Items whose text has a word starting with every word in `query`, ordered
    /// like `recent`. A query with no searchable words matches nothing.
    func search(_ query: String, limit: Int) throws -> [ClipItem]
    func itemID(withHash hash: String) throws -> ClipItem.ID?
    /// Marks an item as just used, moving it to the top of history.
    func touch(_ id: ClipItem.ID, at date: Date) throws
    /// Removes items and any files holding their data.
    func delete(_ ids: [ClipItem.ID]) throws
    func setPinned(_ id: ClipItem.ID, _ pinned: Bool) throws
    /// The full searchable text stored for an item, or `nil` if it doesn't exist.
    func text(for id: ClipItem.ID) throws -> String?
    /// The stored type→data map for an item, or `nil` if it doesn't exist.
    func representations(for id: ClipItem.ID) throws -> [PasteboardType: Data]?
}
