import AppKit
import ClipCore

/// The menu bar icon and its menu: recent items, pause, clear and quit.
///
/// `NSMenu` is built synchronously when it opens, so the controller keeps a
/// cached copy of recent items, refreshed whenever `ClipHistory` changes.
@MainActor
final class StatusMenuController: NSObject, NSMenuDelegate {
    static let recentCount = 10
    private static let previewLength = 60

    private let history: ClipHistory
    private let statusItem: NSStatusItem
    private let menu = NSMenu()
    private var recent: [ClipItem] = []
    private var isPaused = false
    private var observation: Task<Void, Never>?

    init(history: ClipHistory) {
        self.history = history
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        menu.delegate = self
        menu.autoenablesItems = false
        statusItem.menu = menu
        updateIcon()
        observe()
    }

    private func observe() {
        observation = Task { [weak self, history] in
            let changes = await history.changes()
            await self?.refresh()
            for await _ in changes {
                await self?.refresh()
            }
        }
    }

    private func refresh() async {
        do {
            recent = try await history.recent(limit: Self.recentCount)
        } catch {
            Log.app.error("Could not load recent items: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func updateIcon() {
        guard let button = statusItem.button else { return }
        button.image = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: "clipt")
        button.appearsDisabled = isPaused
        button.toolTip = isPaused ? "clipt — capture paused" : "clipt"
    }

    // MARK: NSMenuDelegate

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if isPaused {
            let note = NSMenuItem(title: "Capture paused", action: nil, keyEquivalent: "")
            note.isEnabled = false
            menu.addItem(note)
            menu.addItem(.separator())
        }

        if recent.isEmpty {
            let empty = NSMenuItem(title: "No clipboard history yet", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for (index, item) in recent.enumerated() {
                menu.addItem(menuItem(for: item, index: index))
            }
        }

        menu.addItem(.separator())
        let pause = NSMenuItem(
            title: isPaused ? "Resume Capture" : "Pause Capture",
            action: #selector(togglePause), keyEquivalent: "")
        pause.target = self
        menu.addItem(pause)

        let clear = NSMenuItem(title: "Clear History…", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        clear.isEnabled = recent.contains { !$0.isPinned }
        menu.addItem(clear)

        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit clipt", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func menuItem(for item: ClipItem, index: Int) -> NSMenuItem {
        let menuItem = NSMenuItem(
            title: Self.title(for: item),
            action: #selector(copyItem(_:)),
            keyEquivalent: index < 9 ? String(index + 1) : "")
        menuItem.target = self
        menuItem.tag = Int(item.id)
        menuItem.attributedTitle = Self.attributedTitle(menuItem.title, symbol: Self.symbol(for: item))
        menuItem.toolTip = Self.tooltip(for: item)
        return menuItem
    }

    // MARK: Actions

    @objc private func copyItem(_ sender: NSMenuItem) {
        let id = ClipItem.ID(sender.tag)
        Task {
            do {
                let payload = try await history.pasteboardPayload(for: id, plainText: false)
                PasteboardWriter.write(payload)
            } catch {
                Log.app.error("Could not copy item \(id): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    @objc private func togglePause() {
        isPaused.toggle()
        updateIcon()
        let paused = isPaused
        Task { await history.setPaused(paused) }
    }

    @objc private func clearHistory() {
        let alert = NSAlert()
        alert.messageText = "Clear clipboard history?"
        alert.informativeText = "This removes every item except pinned ones. It can't be undone."
        alert.addButton(withTitle: "Clear History")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        Task {
            do {
                try await history.clear(keepingPinned: true)
            } catch {
                Log.app.error("Could not clear history: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: Formatting

    static func title(for item: ClipItem) -> String {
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
        return oneLine.count > previewLength ? String(oneLine.prefix(previewLength - 1)) + "…" : oneLine
    }

    /// The title with its kind symbol drawn inline. Recent macOS versions decide
    /// for themselves whether to show `NSMenuItem.image`; inline text always renders.
    static func attributedTitle(_ title: String, symbol: String) -> NSAttributedString {
        let font = NSFont.menuFont(ofSize: 0)
        let result = NSMutableAttributedString()
        let configuration = NSImage.SymbolConfiguration(pointSize: font.pointSize, weight: .regular)
        if let symbolImage = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) {
            // Center every symbol in the same square so titles line up.
            let side = ceil(font.pointSize * 1.3)
            let slot = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
                let size = symbolImage.size
                symbolImage.draw(in: NSRect(
                    x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2,
                    width: size.width, height: size.height))
                return true
            }
            slot.isTemplate = true  // follows the menu's text color and highlight
            let attachment = NSTextAttachment()
            attachment.image = slot
            attachment.bounds = CGRect(x: 0, y: (font.capHeight - side) / 2, width: side, height: side)
            result.append(NSAttributedString(attachment: attachment))
            result.append(NSAttributedString(string: " "))
        }
        result.append(NSAttributedString(string: title))
        result.addAttribute(.font, value: font, range: NSRange(location: 0, length: result.length))
        return result
    }

    static func symbol(for item: ClipItem) -> String {
        if item.isPinned { return "pin.fill" }
        switch item.kind {
        case .text: return "text.alignleft"
        case .richText: return "textformat"
        case .image: return "photo"
        case .file: return "doc"
        }
    }

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return formatter
    }()

    static func tooltip(for item: ClipItem) -> String {
        var parts: [String] = []
        if let source = item.sourceBundleID,
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: source) {
            parts.append(FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
        }
        parts.append(relativeFormatter.localizedString(for: item.lastUsedAt, relativeTo: Date()))
        return parts.joined(separator: " · ")
    }
}
