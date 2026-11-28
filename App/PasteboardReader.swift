import AppKit
import ClipCore

/// Turns the system pasteboard into a `PasteboardSnapshot`.
enum PasteboardReader {
    /// Reads the types clipt stores plus the marker types, and nothing else, so
    /// large private formats are never loaded. v1 reads the first pasteboard item
    /// only (`data(forType:)` returns the first item's data).
    @MainActor
    static func snapshot(of pasteboard: NSPasteboard, source: String?) -> PasteboardSnapshot {
        let offered = Set((pasteboard.types ?? []).map { PasteboardType($0.rawValue) })
        var representations: [PasteboardType: Data] = [:]
        for type in offered.intersection(PasteboardType.captured.union(PasteboardType.markers)) {
            // Markers often carry no data; their presence is what matters.
            representations[type] = pasteboard.data(forType: NSPasteboard.PasteboardType(type.rawValue)) ?? Data()
        }
        return PasteboardSnapshot(representations: representations, sourceBundleID: source)
    }
}
