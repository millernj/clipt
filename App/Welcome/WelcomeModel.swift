import KeyboardShortcuts
import Observation

/// What the welcome window shows that can change while it's open.
@MainActor
@Observable
final class WelcomeModel {
    private(set) var canPaste = Paster.isTrusted
    private(set) var hotkey = WelcomeModel.currentHotkey

    private static var currentHotkey: String? {
        KeyboardShortcuts.getShortcut(for: .togglePanel)?.description
    }

    /// Re-reads both, assigning only on change so the view isn't redrawn every tick.
    func refresh() {
        let canPaste = Paster.isTrusted
        if canPaste != self.canPaste { self.canPaste = canPaste }
        let hotkey = Self.currentHotkey
        if hotkey != self.hotkey { self.hotkey = hotkey }
    }
}
