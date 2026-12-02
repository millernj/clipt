import AppKit
import ClipCore
import KeyboardShortcuts
import SwiftUI

extension KeyboardShortcuts.Name {
    static let togglePanel = Self("togglePanel", initial: .init(.v, modifiers: [.command, .shift]))
}

/// Shows and hides the history panel and handles its keyboard commands.
@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    static let size = NSSize(width: 880, height: 480)

    /// Where the user last moved or resized the panel. Kept in memory only, so
    /// each launch starts centered at the default size.
    private var userFrame: NSRect?

    private let history: ClipHistory
    private let model: PanelModel
    private let openSettings: () -> Void
    private var panel: HistoryPanel!
    private var keyMonitor: Any?
    private var observation: Task<Void, Never>?

    var isVisible: Bool { panel.isVisible }

    init(history: ClipHistory, openSettings: @escaping () -> Void) {
        self.history = history
        self.openSettings = openSettings
        model = PanelModel(history: history)
        super.init()
        panel = makePanel()  // built at launch so the first ⇧⌘V shows a ready panel
        KeyboardShortcuts.onKeyDown(for: .togglePanel) { [weak self] in
            self?.toggle()
        }
        observeHistory()
    }

    private func makePanel() -> HistoryPanel {
        let panel = HistoryPanel(contentRect: NSRect(origin: .zero, size: Self.size))
        panel.delegate = self
        let view = HistoryView(
            model: model,
            onChoose: { [weak self] item in self?.choose(item, plainText: false) },
            onEnablePaste: { [weak self] in
                self?.close()
                Paster.requestAccess()
            })
        panel.contentView = Self.glassContainer(around: NSHostingView(rootView: view))
        return panel
    }

    static let cornerRadius: CGFloat = 16

    /// The panel's background: Liquid Glass on macOS 26 and later (which follows
    /// the Clear/Tinted appearance setting and Reduce Transparency), a HUD-style
    /// material on macOS 15. Either way it defines the panel's rounded shape.
    private static func glassContainer(around content: NSView) -> NSView {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = cornerRadius
            glass.contentView = content
            return glass
        }
        let material = NSVisualEffectView()
        material.material = .popover
        material.blendingMode = .behindWindow
        material.state = .active
        material.wantsLayer = true
        material.layer?.cornerRadius = cornerRadius
        material.layer?.cornerCurve = .continuous
        material.layer?.masksToBounds = true
        content.translatesAutoresizingMaskIntoConstraints = false
        material.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: material.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: material.trailingAnchor),
            content.topAnchor.constraint(equalTo: material.topAnchor),
            content.bottomAnchor.constraint(equalTo: material.bottomAnchor),
        ])
        return material
    }

    private func observeHistory() {
        observation = Task { [weak self, history] in
            for await _ in await history.changes() {
                guard let self, self.isVisible else { continue }
                self.model.reload()
            }
        }
    }

    // MARK: Showing and hiding

    func toggle() {
        isVisible ? close() : show()
    }

    func show() {
        model.canPaste = Paster.isTrusted
        model.hotkey = KeyboardShortcuts.getShortcut(for: .togglePanel)?.description
        model.panelWillOpen()
        if let userFrame, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(userFrame) }) {
            panel.setFrame(userFrame, display: false)
        } else {
            panel.setContentSize(Self.size)
            center(on: Self.activeScreen())
        }
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
        model.requestSearchFocus()
    }
    func close() {
        removeKeyMonitor()
        panel.orderOut(nil)
    }

    /// The screen containing the mouse pointer, which is where the user is looking.
    private static func activeScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    private func center(on screen: NSScreen?) {
        guard let visible = screen?.visibleFrame else { panel.center(); return }
        let size = panel.frame.size
        // Slightly above center, like Spotlight.
        let origin = NSPoint(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2 + visible.height / 10)
        panel.setFrameOrigin(origin)
    }

    func windowDidMove(_ notification: Notification) { rememberFrame() }
    func windowDidResize(_ notification: Notification) { rememberFrame() }

    /// Only frames the user chose: moves and resizes while the panel is on screen.
    private func rememberFrame() {
        guard panel.isVisible, panel.inLiveResize || NSEvent.pressedMouseButtons != 0 else { return }
        userFrame = panel.frame
    }

    func windowDidResignKey(_ notification: Notification) {
        // Clicking anywhere else dismisses the panel.
        close()
    }

    // MARK: Keyboard

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.panel else { return event }
            return self.handle(event) ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    private enum KeyCode {
        static let returnKey: UInt16 = 36
        static let enter: UInt16 = 76
        static let escape: UInt16 = 53
        static let delete: UInt16 = 51
        static let up: UInt16 = 126
        static let down: UInt16 = 125
    }

    /// Returns true when the event was a panel command and should not reach the search field.
    private func handle(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        switch event.keyCode {
        case KeyCode.escape:
            close()
            return true
        case KeyCode.up:
            model.moveSelection(by: -1)
            return true
        case KeyCode.down:
            model.moveSelection(by: 1)
            return true
        case KeyCode.returnKey, KeyCode.enter:
            if let item = model.selectedItem {
                choose(item, plainText: modifiers.contains(.option))
            }
            return true
        case KeyCode.delete where modifiers == .command:
            if let item = model.selectedItem { delete(item) }
            return true
        default:
            break
        }
        guard modifiers == .command, let key = event.charactersIgnoringModifiers?.lowercased() else { return false }
        if key == "," {
            close()
            openSettings()
            return true
        }
        if key == "p" {
            if let item = model.selectedItem { togglePin(item) }
            return true
        }
        if let digit = Int(key), (1...9).contains(digit) {
            if let item = model.item(atPosition: digit) { choose(item, plainText: false) }
            return true
        }
        return false
    }

    // MARK: Actions

    /// Puts the item on the clipboard, closes the panel, and pastes it into the
    /// app that was frontmost (still frontmost, since the panel never activates
    /// clipt). Without Accessibility permission it stops after copying.
    private func choose(_ item: ClipItem, plainText: Bool) {
        close()
        Task {
            do {
                let payload = try await history.pasteboardPayload(for: item.id, plainText: plainText)
                PasteboardWriter.write(payload)
                guard Paster.isTrusted else { return }
                // Let the previous app become key again before it receives ⌘V.
                try? await Task.sleep(for: .milliseconds(60))
                Paster.pasteIntoFrontmostApp()
            } catch {
                Log.app.error("Could not paste item \(item.id): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func togglePin(_ item: ClipItem) {
        Task {
            do {
                if item.isPinned { try await history.unpin(item.id) } else { try await history.pin(item.id) }
            } catch {
                Log.app.error("Could not pin item \(item.id): \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func delete(_ item: ClipItem) {
        // Keep the selection at the same position after the row disappears.
        if let index = model.items.firstIndex(where: { $0.id == item.id }) {
            let neighbors = model.items.indices.contains(index + 1) ? model.items[index + 1] : (index > 0 ? model.items[index - 1] : nil)
            model.selectedID = neighbors?.id
        }
        Task {
            do {
                try await history.delete(item.id)
            } catch {
                Log.app.error("Could not delete item \(item.id): \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
