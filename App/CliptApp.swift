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
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let store = try GRDBClipStore(directory: Self.supportDirectory())
            let history = ClipHistory(store: store)
            let poller = ClipboardPoller(history: history)
            poller.start()
            self.history = history
            self.poller = poller
        } catch {
            Log.app.fault("Could not open history: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert(error: error)
            alert.messageText = "clipt couldn't open its history database."
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        installStatusItem()
    }

    /// `~/Library/Application Support/clipt/`
    private static func supportDirectory() throws -> URL {
        try FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("clipt", isDirectory: true)
    }

    /// A placeholder menu so the app can be quit; build step 3 fills it in.
    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "list.clipboard", accessibilityDescription: "clipt")
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit clipt", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }
}

enum Log {
    static let app = Logger(subsystem: "dev.noahmiller.clipt", category: "app")
    static let capture = Logger(subsystem: "dev.noahmiller.clipt", category: "capture")
}
