import AppKit
import SwiftUI

/// Gets a new user set up: the hotkey, Accessibility and launch at login.
struct WelcomeView: View {
    var model: WelcomeModel
    var launchAtLogin: LaunchAtLogin
    var onGetStarted: () -> Void

    static let width: CGFloat = 480

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                Text("Welcome to clipt")
                    .font(.title.bold())
                Text("clipt keeps a history of everything you copy.")
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 20) {
                step(symbol: "keyboard", title: "Open your history") {
                    if let hotkey = model.hotkey {
                        Text("Press \(Text(hotkey).bold()) in any app to open the history panel. You can change this shortcut in Settings.")
                    } else {
                        Text("Choose a shortcut for opening the history panel in Settings, or use Open History in the menu bar.")
                    }
                }

                step(symbol: "hand.raised", title: "Paste into the app you're using") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("To paste the item you choose straight into the app you were using, clipt needs Accessibility permission. Without it, clipt copies the item and you press ⌘V yourself.")
                        accessibilityStatus
                    }
                }

                step(symbol: "power", title: "Start with your Mac") {
                    LaunchAtLoginToggle(launchAtLogin: launchAtLogin)
                }
            }

            Button("Get Started", action: onGetStarted)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
        .padding(32)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var accessibilityStatus: some View {
        if model.canPaste {
            Label("Accessibility permission granted", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else {
            HStack(spacing: 12) {
                Label("Not granted", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.secondary)
                Button("Grant Accessibility…") { Paster.requestAccess() }
            }
        }
    }

    private func step(symbol: String, title: String, @ViewBuilder content: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline)
                content()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
