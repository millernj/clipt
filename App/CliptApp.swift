import AppKit
import ClipCore
import SwiftUI
import os

@main
struct CliptApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // A scene is required; the real settings window is SettingsWindowController.
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var history: ClipHistory?
    private var poller: ClipboardPoller?
    private var statusMenu: StatusMenuController?
    private var panel: PanelController?
    private var settings: SettingsStore?
    private var settingsWindow: SettingsWindowController?
    private var welcomeWindow: WelcomeWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let store = try GRDBClipStore(directory: Self.supportDirectory())
            // Saved settings apply from the first copy, and limits changed
            // while clipt wasn't running (or items that aged out) apply now.
            let saved = SettingsStore.load()
            let history = ClipHistory(store: store, settings: saved)
            Task {
                do {
                    try await history.prune()
                } catch {
                    Log.app.error("Could not prune history: \(error.localizedDescription, privacy: .public)")
                }
            }
            let poller = ClipboardPoller(history: history)
            poller.start()
            self.history = history
            self.poller = poller
            let settings = SettingsStore(settings: saved, history: history)
            // One login item state, so Settings and the welcome window stay in sync.
            let launchAtLogin = LaunchAtLogin()
            let settingsWindow = SettingsWindowController(
                store: settings, history: history, launchAtLogin: launchAtLogin)
            self.settings = settings
            self.settingsWindow = settingsWindow
            let panel = PanelController(history: history, openSettings: { settingsWindow.show() })
            self.panel = panel
            statusMenu = StatusMenuController(
                history: history,
                openHistory: { panel.show() },
                openSettings: { settingsWindow.show() })
            let welcomeWindow = WelcomeWindowController(launchAtLogin: launchAtLogin)
            self.welcomeWindow = welcomeWindow
            welcomeWindow.showIfFirstLaunch()
        } catch {
            Log.app.fault("Could not open history: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert(error: error)
            alert.messageText = "clipt couldn't open its history database."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
    }

    /// `~/Library/Application Support/clipt/`
    private static func supportDirectory() throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("clipt", isDirectory: true)
    }
}

enum Log {
    static let app = Logger(subsystem: "dev.noahmiller.clipt", category: "app")
    static let capture = Logger(subsystem: "dev.noahmiller.clipt", category: "capture")
}
