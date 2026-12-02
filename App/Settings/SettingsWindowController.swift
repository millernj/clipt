import AppKit
import ClipCore
import SwiftUI

/// The settings window: General, Privacy and About as toolbar tabs.
///
/// An AppKit window rather than a SwiftUI `Settings` scene: since macOS 14 a
/// `Settings` scene can only be opened from inside SwiftUI (`SettingsLink` or
/// `openSettings`), and clipt opens it from its `NSStatusItem` menu and panel.
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let store: SettingsStore
    private let history: ClipHistory
    private let launchAtLogin: LaunchAtLogin
    private var window: NSWindow?
    /// The app that was in front when the window opened, to return to on close.
    private var previousApp: NSRunningApplication?

    init(store: SettingsStore, history: ClipHistory, launchAtLogin: LaunchAtLogin) {
        self.store = store
        self.history = history
        self.launchAtLogin = launchAtLogin
    }

    /// Shows the window in front of other apps, ready to type into.
    func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        if !window.isVisible { window.center() }
        if !NSApp.isActive { previousApp = NSWorkspace.shared.frontmostApplication }
        // Opened from the status menu or the non-activating panel, clipt isn't
        // active, and the cooperative `activate()` is refused while another app is.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        tabs.addTabViewItem(Self.tab("General", symbol: "gearshape",
                                     GeneralSettingsView(store: store, launchAtLogin: launchAtLogin)))
        tabs.addTabViewItem(Self.tab("Privacy", symbol: "hand.raised",
                                     PrivacySettingsView(store: store, history: history)))
        tabs.addTabViewItem(Self.tab("About", symbol: "info.circle", AboutView()))

        let window = SettingsWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }

    private static func tab(_ label: String, symbol: String, _ view: some View) -> NSTabViewItem {
        let host = NSHostingController(rootView: view)
        host.title = label  // becomes the window title while the tab is selected
        host.sizingOptions = .preferredContentSize  // the window fits each tab
        let item = NSTabViewItem(viewController: host)
        item.label = label
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        return item
    }

    func windowWillClose(_ notification: Notification) {
        // clipt has no other windows: hand focus back to the app the user was in.
        guard let previousApp, !previousApp.isTerminated else { return }
        self.previousApp = nil
        NSApp.yieldActivation(to: previousApp)
        previousApp.activate()
    }
}

/// Handles ⌘W, and swallows ⌘, so it doesn't open SwiftUI's empty `Settings` scene.
private final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers {
        case "w":
            performClose(nil)
            return true
        case ",":
            return true
        default:
            return super.performKeyEquivalent(with: event)
        }
    }
}
