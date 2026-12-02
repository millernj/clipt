import AppKit
import ClipCore
import KeyboardShortcuts
import SwiftUI

/// Hotkey, launch at login and retention limits.
struct GeneralSettingsView: View {
    @Bindable var store: SettingsStore
    var launchAtLogin: LaunchAtLogin

    static let historyLimits = [100, 500, 1_000, 5_000, 10_000]
    static let sizeCapsMB = [1, 5, 10, 20, 50, 100]
    static let ages: [(label: String, seconds: TimeInterval)] = [
        ("1 day", 86_400),
        ("1 week", 7 * 86_400),
        ("1 month", 30 * 86_400),
        ("3 months", 90 * 86_400),
        ("1 year", 365 * 86_400),
    ]
    private static let megabyte = 1024 * 1024

    var body: some View {
        Form {
            Section {
                LabeledContent("Open history:") {
                    KeyboardShortcuts.Recorder(for: .togglePanel)
                }
                launchAtLoginToggle
            }

            Section {
                Picker("Keep up to:", selection: $store.settings.historyLimit) {
                    ForEach(Self.including(store.settings.historyLimit, in: Self.historyLimits), id: \.self) { limit in
                        Text("\(limit.formatted()) items").tag(limit)
                    }
                }
                Picker("Remove items after:", selection: $store.settings.maxAge) {
                    Text("Never").tag(TimeInterval?.none)
                    ForEach(Self.ages, id: \.seconds) { age in
                        Text(age.label).tag(TimeInterval?.some(age.seconds))
                    }
                    if let custom = store.settings.maxAge, !Self.ages.contains(where: { $0.seconds == custom }) {
                        Text(Duration.seconds(custom).formatted(.units(allowed: [.days, .hours, .minutes])))
                            .tag(TimeInterval?.some(custom))
                    }
                }
                Picker("Skip copies larger than:", selection: sizeCapMB) {
                    ForEach(Self.including(sizeCapMB.wrappedValue, in: Self.sizeCapsMB), id: \.self) { mb in
                        Text("\(mb) MB").tag(mb)
                    }
                }
            } header: {
                Text("History")
            } footer: {
                Text("Pinned items are never removed by these limits. Lowering a limit removes items right away.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { launchAtLogin.refresh() }
        // Catches changes made in System Settings → Login Items while clipt was in the background.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
    }

    private var launchAtLoginToggle: some View {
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
    }

    /// The size cap in whole megabytes.
    private var sizeCapMB: Binding<Int> {
        Binding(
            get: { max(store.settings.sizeCap / Self.megabyte, 1) },
            set: { store.settings.sizeCap = $0 * Self.megabyte })
    }

    /// The choices, plus the current value if it isn't one of them (set by an
    /// older version, or by hand), so the picker never shows blank.
    private static func including(_ value: Int, in choices: [Int]) -> [Int] {
        choices.contains(value) ? choices : (choices + [value]).sorted()
    }
}
