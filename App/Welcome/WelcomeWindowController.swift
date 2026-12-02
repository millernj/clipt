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
    private var host: NSHostingController<WelcomeView>?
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
        self.host = host
        // Not `.preferredContentSize`: letting this view size the window makes
        // AppKit abort on first show with "more Update Constraints in Window
        // passes than there are views in the window". The window is sized to
        // fit here instead, and again by `fitToContent()` when the content grows.
        host.sizingOptions = []
        let window = NSWindow(contentViewController: host)
        if let ideal = idealContentSize { window.setContentSize(ideal) }
        window.title = "Welcome to clipt"
        window.titleVisibility = .hidden  // the view has its own heading
        window.styleMask = [.titled, .closable]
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
            MainActor.assumeIsolated {
                self?.model.refresh()
                self?.fitToContent()
            }
        }
        // Common modes, so it keeps checking while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    /// The view's ideal size at its fixed width. Not the content view's
    /// `fittingSize`: with `sizingOptions` empty that is 0×0.
    private var idealContentSize: NSSize? {
        host?.sizeThatFits(in: NSSize(width: WelcomeView.width, height: .greatestFiniteMagnitude))
    }

    /// Resizes the window, keeping its top edge in place, when the content's
    /// height has changed (such as a launch-at-login error appearing).
    private func fitToContent() {
        guard let window, let content = window.contentView, let ideal = idealContentSize,
              abs(ideal.height - content.frame.height) >= 1 else { return }
        var frame = window.frameRect(forContentRect: NSRect(origin: .zero, size: ideal))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.setFrame(frame, display: true, animate: true)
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
