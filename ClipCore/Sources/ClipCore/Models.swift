import Foundation

/// A pasteboard type identifier (a UTI string such as `public.utf8-plain-text`).
public struct PasteboardType: RawRepresentable, Hashable, Sendable, Comparable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    // Content types clipt keeps.
    public static let string = PasteboardType("public.utf8-plain-text")
    public static let rtf = PasteboardType("public.rtf")
    public static let html = PasteboardType("public.html")
    public static let png = PasteboardType("public.png")
    public static let tiff = PasteboardType("public.tiff")
    public static let fileURL = PasteboardType("public.file-url")

    // Marker types (http://nspasteboard.org) and clipt's own self-write marker.
    public static let concealed = PasteboardType("org.nspasteboard.ConcealedType")
    public static let transient = PasteboardType("org.nspasteboard.TransientType")
    public static let cliptSelf = PasteboardType("dev.noahmiller.clipt.self")

    /// The content types clipt stores; everything else on the pasteboard is dropped.
    public static let captured: Set<PasteboardType> = [.string, .rtf, .html, .png, .tiff, .fileURL]
    /// Marker types that change how a copy is handled but are never stored.
    public static let markers: Set<PasteboardType> = [.concealed, .transient, .cliptSelf]
}

/// What was on the pasteboard at one moment, as plain values. The app builds this
/// from `NSPasteboard`; tests construct it directly.
public struct PasteboardSnapshot: Sendable, Equatable {
    /// Every type the pasteboard offered, mapped to its data (markers included).
    public var representations: [PasteboardType: Data]
    /// Bundle ID of the frontmost app when the copy was seen.
    public var sourceBundleID: String?

    public init(representations: [PasteboardType: Data], sourceBundleID: String?) {
        self.representations = representations
        self.sourceBundleID = sourceBundleID
    }
}

public enum ClipKind: String, Sendable, Codable {
    case text, richText, image, file
}

/// One entry in the clipboard history.
public struct ClipItem: Sendable, Equatable, Identifiable {
    public typealias ID = Int64

    public let id: ID
    public let kind: ClipKind
    /// The first 200 characters of the item's text, for list rows.
    public let preview: String
    public let sourceBundleID: String?
    public let createdAt: Date
    /// When the item was last copied or pasted; history is ordered by this.
    public let lastUsedAt: Date
    public let isPinned: Bool
    /// Total bytes of the stored representations.
    public let byteSize: Int
}

/// An item's full stored content, for previews.
public struct ClipContent: Sendable, Equatable {
    /// The stored type→data map (no marker types).
    public let representations: [PasteboardType: Data]
    /// The item's full text: the plain string, or text extracted from RTF/HTML.
    public let text: String
    /// Structured rich text from the copy's HTML, or nil when there is none.
    public let formatted: FormattedText?

    public init(representations: [PasteboardType: Data], text: String, formatted: FormattedText? = nil) {
        self.representations = representations
        self.text = text
        self.formatted = formatted
    }
}

public enum SkipReason: Sendable, Equatable {
    case paused, concealed, transient, ignoredApp, overSizeCap, empty
}

public enum IngestResult: Sendable, Equatable {
    case captured(ClipItem.ID)
    case movedToTop(ClipItem.ID)
    case skipped(SkipReason)
}

/// User-tunable capture and retention settings.
public struct ClipSettings: Sendable, Equatable {
    /// Unpinned items kept at most.
    public var historyLimit: Int
    /// Unpinned items older than this (by last use) are pruned; `nil` keeps them forever.
    public var maxAge: TimeInterval?
    /// Copies larger than this many bytes are skipped.
    public var sizeCap: Int
    /// Bundle IDs whose copies are never recorded.
    public var ignoredBundleIDs: Set<String>
    /// Skip copies carrying the concealed or transient marker.
    public var skipConcealedAndTransient: Bool

    public static let defaultIgnoredBundleIDs: Set<String> = [
        "com.1password.1password",
        "com.agilebits.onepassword7",
        "com.bitwarden.desktop",
        "com.apple.keychainaccess",
        "com.apple.Passwords",
        "com.lastpass.LastPass",
    ]

    public init(
        historyLimit: Int = 1_000,
        maxAge: TimeInterval? = nil,
        sizeCap: Int = 20 * 1024 * 1024,
        ignoredBundleIDs: Set<String> = ClipSettings.defaultIgnoredBundleIDs,
        skipConcealedAndTransient: Bool = true
    ) {
        self.historyLimit = historyLimit
        self.maxAge = maxAge
        self.sizeCap = sizeCap
        self.ignoredBundleIDs = ignoredBundleIDs
        self.skipConcealedAndTransient = skipConcealedAndTransient
    }
}
