import AppKit
import ClipCore
import SwiftUI
import UniformTypeIdentifiers

/// Ignored apps, the concealed/transient toggle and Clear History.
struct PrivacySettingsView: View {
    @Bindable var store: SettingsStore
    var history: ClipHistory

    @State private var selection: Set<String> = []

    var body: some View {
        Form {
            Section {
                ignoredAppsList
            } header: {
                Text("Ignored apps")
            } footer: {
                Text("Nothing copied in these apps is recorded.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(isOn: $store.settings.skipConcealedAndTransient) {
                    Text("Skip passwords and temporary copies")
                    Text("Apps such as password managers mark these copies as concealed or transient.")
                }
            }

            Section {
                LabeledContent {
                    Button("Clear History…") { ClearHistoryPrompt.run(history: history) }
                } label: {
                    Text("Clipboard history")
                    Text("Removes every item except pinned ones.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var ignoredApps: [IgnoredApp] {
        store.settings.ignoredBundleIDs.map(IgnoredApp.init)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var ignoredAppsList: some View {
        VStack(alignment: .leading, spacing: 0) {
            List(ignoredApps, selection: $selection) { app in
                HStack(spacing: 8) {
                    Image(nsImage: app.icon)
                        .resizable()
                        .frame(width: 20, height: 20)
                    Text(app.name)
                    if !app.isInstalled {
                        Text(app.id)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .help(app.id)
            }
            .frame(height: 170)
            .onDeleteCommand(perform: removeSelected)

            Divider()
            HStack(spacing: 0) {
                Button(action: addApp) { Image(systemName: "plus").frame(width: 22, height: 20) }
                    .help("Ignore another app")
                Divider().frame(height: 16)
                Button(action: removeSelected) { Image(systemName: "minus").frame(width: 22, height: 20) }
                    .help("Stop ignoring the selected apps")
                    .disabled(selection.isEmpty)
                Spacer()
            }
            .buttonStyle(.borderless)
            .padding(4)
        }
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.title = "Choose an App to Ignore"
        panel.prompt = "Ignore"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK else { return }
        let ids = panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier }
        store.settings.ignoredBundleIDs.formUnion(ids)
    }

    private func removeSelected() {
        store.settings.ignoredBundleIDs.subtract(selection)
        selection = []
    }
}

/// An ignored bundle ID with a name and icon to show for it.
private struct IgnoredApp: Identifiable {
    let id: String
    let name: String
    let icon: NSImage
    let isInstalled: Bool

    /// Names for the default password managers, shown when they aren't installed.
    private static let knownNames = [
        "com.1password.1password": "1Password",
        "com.agilebits.onepassword7": "1Password 7",
        "com.bitwarden.desktop": "Bitwarden",
        "com.apple.keychainaccess": "Keychain Access",
        "com.apple.Passwords": "Passwords",
        "com.lastpass.LastPass": "LastPass",
    ]

    @MainActor
    init(bundleID: String) {
        id = bundleID
        if let app = ClipItemDisplay.app(for: bundleID) {
            name = app.name
            icon = app.icon
            isInstalled = true
        } else {
            name = Self.knownNames[bundleID] ?? bundleID
            icon = NSWorkspace.shared.icon(for: .application)
            isInstalled = false
        }
    }
}
