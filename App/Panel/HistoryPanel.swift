import AppKit

/// A floating panel that takes keyboard input without activating clipt, so the
/// app you were in stays frontmost and pasting back into it is reliable.
final class HistoryPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel, .resizable, .fullSizeContentView],
            backing: .buffered,
            // Create the window now, not on first show; a deferred non-activating
            // panel doesn't reliably take keyboard focus the first time it opens.
            defer: false)
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        isMovableByWindowBackground = true  // drag from any empty area
        minSize = NSSize(width: 620, height: 340)
        isOpaque = false
        backgroundColor = .clear
        // No window shadow: for borderless windows macOS draws the shadow's
        // outline with its own default corner shape, which pokes out behind the
        // panel's rounded glass.
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .utilityWindow
    }

    // Borderless panels can't become key by default; the search field needs it.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
