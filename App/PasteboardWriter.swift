import AppKit
import ClipCore

/// Writes a `ClipHistory.pasteboardPayload` to the system pasteboard.
enum PasteboardWriter {
    @MainActor
    static func write(_ payload: [PasteboardType: Data], to pasteboard: NSPasteboard = .general) {
        pasteboard.clearContents()
        let types = payload.keys.map { NSPasteboard.PasteboardType($0.rawValue) }
        pasteboard.declareTypes(types, owner: nil)
        for (type, data) in payload {
            pasteboard.setData(data, forType: NSPasteboard.PasteboardType(type.rawValue))
        }
    }
}
