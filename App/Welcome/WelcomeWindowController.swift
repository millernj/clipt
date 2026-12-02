import AppKit
import SwiftUI

/// The welcome window, shown on clipt's first launch only.
@MainActor
final class WelcomeWindowController: NSObject, NSWindowDelegate {
    private static let hasShownWelcomeKey = "hasShownWelcome"

    private let defaults: UserDefaults
    private let launchAtLogin: LaunchAtLogin
    private let model = WelcomeModel()
    private var window: NSWindow?
    private var refreshTimer: Timer?
    /// The app that was in front when the window opened, to return to on close.
    private var previousApp: NSRunningApplication?

    init(launchAtLogin: LaunchAtLogin, defaults: UserDefaults = .standard) {
        self.launchAtLogin = launchAtLogin
        self.defaults = defaults
    }

    /// Shows the window if it has never been shown. It counts as shown as soon
    /// as it appears, so quitting without clicking Get Started doesn't bring it back.
    func showIfFirstLaunch() {
        guard !defaults.bool(forKey: Self.hasShownWelcomeKey) else { return }
        defaults.set(true, forKey: Self.hasShownWelcomeKey)
        show()
    }

    private func show() {
        let window = self.window ?? makeWindow()
        self.window = window
        model.refresh()
        startRefreshing()
        if !window.isVisible { window.center() }
        if !NSApp.isActive { previousApp = NSWorkspace.shared.frontmostApplication }
        // clipt is a menu bar app, so it isn't made active at launch on its own.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let view = WelcomeView(
            model: model,
            launchAtLogin: launchAtLogin,
            onGetStarted: { [weak self] in self?.window?.performClose(nil) })
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        let window = NSWindow(contentViewController: host)
        window.title = "Welcome to clipt"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }

    /// Re-checks Accessibility and the hotkey while the window is open. Neither
    /// has a public change notification: permission is granted in System
    /// Settings, and the hotkey can be rebound in the Settings window meanwhile.
    private func startRefreshing() {
        guard refreshTimer == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.model.refresh() }
        }
        // Common modes, so it keeps checking while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    func windowWillClose(_ notification: Notification) {
        refreshTimer?.invalidate()
        refreshTimer = nil
        // clipt has no other windows: hand focus back to the app the user was in.
        guard let previousApp, !previousApp.isTerminated else { return }
        self.previousApp = nil
        NSApp.yieldActivation(to: previousApp)
        previousApp.activate()
    }
}
