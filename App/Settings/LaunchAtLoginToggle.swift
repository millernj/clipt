import AppKit
import SwiftUI

/// The launch-at-login switch, shared by the General settings tab and the
/// welcome window. Both are bound to the same `LaunchAtLogin`, so they stay in sync.
struct LaunchAtLoginToggle: View {
    var launchAtLogin: LaunchAtLogin

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Launch at login", isOn: Binding(
                get: { launchAtLogin.isEnabled },
                set: { launchAtLogin.setEnabled($0) }))
            if let failure = launchAtLogin.failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.red)
            } else if launchAtLogin.needsApproval {
                HStack(spacing: 4) {
                    Text("Waiting for approval in Login Items.")
                    Button("Open Login Items…") { launchAtLogin.openLoginItemsSettings() }
                        .buttonStyle(.link)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
        .onAppear { launchAtLogin.refresh() }
        // Catches changes made in System Settings → Login Items while clipt was in the background.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
    }
}
