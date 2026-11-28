import AppKit

/// A floating panel that takes keyboard input without activating clipt, so the
/// app you were in stays frontmost and pasting back into it is reliable.
final class HistoryPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            // Create the window now, not on first show; a deferred non-activating
            // panel doesn't reliably take keyboard focus the first time it opens.
            defer: false)
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .utilityWindow
    }

    // Borderless panels can't become key by default; the search field needs it.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
