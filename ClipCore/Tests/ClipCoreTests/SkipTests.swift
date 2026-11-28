import Foundation
import Testing
import ClipCore

@Suite struct SkipTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let snapshot: PasteboardSnapshot
        let settings: ClipSettings
        let paused: Bool
        let expected: SkipReason
        var testDescription: String { name }
    }

    static let text = Data("secret".utf8)

    static let cases: [Case] = [
        Case(name: "paused", snapshot: .text("secret"), settings: ClipSettings(), paused: true, expected: .paused),
        Case(name: "concealed marker",
             snapshot: PasteboardSnapshot(representations: [.string: text, .concealed: Data()], sourceBundleID: "com.example"),
             settings: ClipSettings(), paused: false, expected: .concealed),
        Case(name: "transient marker",
             snapshot: PasteboardSnapshot(representations: [.string: text, .transient: Data()], sourceBundleID: "com.example"),
             settings: ClipSettings(), paused: false, expected: .transient),
        Case(name: "default-ignored password manager",
             snapshot: .text("secret", from: "com.bitwarden.desktop"),
             settings: ClipSettings(), paused: false, expected: .ignoredApp),
        Case(name: "user-ignored app",
             snapshot: .text("secret", from: "com.example.vault"),
             settings: ClipSettings(ignoredBundleIDs: ["com.example.vault"]), paused: false, expected: .ignoredApp),
        Case(name: "over the size cap",
             snapshot: .text(String(repeating: "x", count: 101)),
             settings: ClipSettings(sizeCap: 100), paused: false, expected: .overSizeCap),
    ]

    @Test(arguments: cases)
    func skips(_ c: Case) async throws {
        let f = try Fixture(settings: c.settings)
        await f.history.setPaused(c.paused)

        let result = try await f.history.ingest(c.snapshot)

        #expect(result == .skipped(c.expected))
        #expect(try await f.history.recent().isEmpty)
    }

    @Test func capturesConcealedCopyWhenToggleIsOff() async throws {
        let f = try Fixture(settings: ClipSettings(skipConcealedAndTransient: false))

        let result = try await f.history.ingest(PasteboardSnapshot(
            representations: [.string: Self.text, .concealed: Data()], sourceBundleID: "com.example"))

        guard case .captured = result else { Issue.record("expected capture, got \(result)"); return }
    }

    @Test func capturesCopyExactlyAtSizeCap() async throws {
        let f = try Fixture(settings: ClipSettings(sizeCap: 100))

        let result = try await f.history.ingest(.text(String(repeating: "x", count: 100)))

        guard case .captured = result else { Issue.record("expected capture, got \(result)"); return }
    }

    @Test func resumingCaptureRecordsAgain() async throws {
        let f = try Fixture()
        await f.history.setPaused(true)
        await f.history.setPaused(false)

        let result = try await f.history.ingest(.text("hello"))

        guard case .captured = result else { Issue.record("expected capture, got \(result)"); return }
    }

    @Test(arguments: ["", "   ", "\n\t "])
    func skipsBlankTextCopies(_ text: String) async throws {
        let f = try Fixture()

        let result = try await f.history.ingest(.text(text))

        #expect(result == .skipped(.empty))
        #expect(try await f.history.recent().isEmpty)
    }
}
