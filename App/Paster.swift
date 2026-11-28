import AppKit
import ApplicationServices

/// Sends a synthetic ⌘V to whichever app is frontmost. Needs Accessibility
/// permission; without it clipt only copies.
@MainActor
enum Paster {
    /// Whether clipt may post keyboard events. Checked live: granting permission
    /// in System Settings takes effect without restarting clipt.
    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that adds clipt to the Accessibility list, and
    /// opens the right System Settings pane.
    static func requestAccess() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private static let vKeyCode: CGKeyCode = 9

    /// Posts ⌘V. The events carry only the Command flag, so modifiers the user is
    /// still holding (⌥ from ⌥↩) don't turn it into a different shortcut.
    static func pasteIntoFrontmostApp() {
        guard isTrusted else { return }
        let source = CGEventSource(stateID: .combinedSessionState)
        // Keep the user's own keystrokes from mixing into ours for a moment.
        source?.setLocalEventsFilterDuringSuppressionState(
            [.permitLocalMouseEvents, .permitSystemDefinedEvents],
            state: .eventSuppressionStateSuppressionInterval)
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cgSessionEventTap)
        up?.post(tap: .cgSessionEventTap)
    }
}
