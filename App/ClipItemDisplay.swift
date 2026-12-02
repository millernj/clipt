import AppKit
import ClipCore

/// How a `ClipItem` is shown in the menu and the panel.
@MainActor
enum ClipItemDisplay {
    /// The preview on one line (line breaks shown as ⏎), truncated to `maxLength`.
    static func title(for item: ClipItem, maxLength: Int = 60) -> String {
        let oneLine = item.preview
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ⏎ ")
        if oneLine.isEmpty {
            switch item.kind {
            case .image: return "Image"
            case .file: return "File"
            case .text, .richText: return "(blank)"
            }
        }
        return oneLine.count > maxLength ? String(oneLine.prefix(maxLength - 1)) + "…" : oneLine
    }

    /// SF Symbol for the item's kind (or a pin when pinned).
    static func symbol(for item: ClipItem) -> String {
        if item.isPinned { return "pin.fill" }
        switch item.kind {
        case .text: return "text.alignleft"
        case .richText: return "textformat"
        case .image: return "photo"
        case .file: return "doc"
        }
    }

    private static var appCache: [String: (name: String, icon: NSImage)?] = [:]

    /// The installed app's name and icon, or nil when it isn't installed.
    static func app(for bundleID: String?) -> (name: String, icon: NSImage)? {
        guard let bundleID else { return nil }
        if let cached = appCache[bundleID] { return cached }
        let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID).map { url in
            (name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""),
             icon: NSWorkspace.shared.icon(forFile: url.path))
        }
        appCache[bundleID] = app
        return app
    }

    static func sourceAppName(for item: ClipItem) -> String? { app(for: item.sourceBundleID)?.name }
    static func sourceAppIcon(for item: ClipItem) -> NSImage? { app(for: item.sourceBundleID)?.icon }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

    static func relativeTime(for item: ClipItem, now: Date = Date()) -> String {
        // Stored times can round a hair into the future ("in 0 sec.").
        if now.timeIntervalSince(item.lastUsedAt) < 5 { return "just now" }
        return relativeFormatter.localizedString(for: item.lastUsedAt, relativeTo: now)
    }
}
