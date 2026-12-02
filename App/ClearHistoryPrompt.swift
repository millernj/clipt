import AppKit
import ClipCore

/// Asks before clearing history, from the menu or the settings window.
@MainActor
enum ClearHistoryPrompt {
    static func run(history: ClipHistory) {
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
}
