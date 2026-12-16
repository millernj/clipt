import AppKit
import SwiftUI

/// The app's name, version and build, and the licenses of the software it includes.
struct AboutView: View {
    @State private var showsAcknowledgements = false

    private var info: [String: Any] { Bundle.main.infoDictionary ?? [:] }
    private var version: String { info["CFBundleShortVersionString"] as? String ?? "?" }
    private var build: String { info["CFBundleVersion"] as? String ?? "?" }

    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)
            Text("clipt")
                .font(.title.bold())
            Text("Version \(version) (\(build))")
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Button("Acknowledgements…") { showsAcknowledgements = true }
                .padding(.top, 8)
        }
        .padding(32)
        .frame(width: 480)
        .sheet(isPresented: $showsAcknowledgements) { AcknowledgementsView() }
    }
}

/// The license notices that clipt's dependencies require it to ship with.
struct AcknowledgementsView: View {
    @Environment(\.dismiss) private var dismiss

    private let text = Bundle.main.url(forResource: "Acknowledgements", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "Acknowledgements are missing from this build."

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            }
            Divider()
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding()
        }
        .frame(width: 520, height: 420)
    }
}
