import AppKit
import ClipCore
import SwiftUI
import os

@main
struct CliptApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // The settings window arrives in build step 7.
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var history: ClipHistory?
    private var poller: ClipboardPoller?
    private var statusMenu: StatusMenuController?
    private var panel: PanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let store = try GRDBClipStore(directory: Self.supportDirectory())
            let history = ClipHistory(store: store)
            let poller = ClipboardPoller(history: history)
            poller.start()
            self.history = history
            self.poller = poller
            let panel = PanelController(history: history)
            self.panel = panel
            statusMenu = StatusMenuController(history: history, openHistory: { panel.show() })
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
