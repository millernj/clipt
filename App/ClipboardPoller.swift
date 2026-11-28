import AppKit
import ClipCore

/// Watches the general pasteboard for copies and feeds them to `ClipHistory`.
///
/// macOS has no clipboard-change notification, so this checks `changeCount`
/// every half second. `NSPasteboard` is main-thread only, so reading happens on
/// the main actor; snapshots then go through one serial queue so they're
/// ingested in the order they were copied.
@MainActor
final class ClipboardPoller {
    static let interval: TimeInterval = 0.5

    private let history: ClipHistory
    private let pasteboard: NSPasteboard
    private var lastChangeCount: Int
    private var timer: Timer?
    private let queue: AsyncStream<PasteboardSnapshot>.Continuation
    private let consumer: Task<Void, Never>

    init(history: ClipHistory, pasteboard: NSPasteboard = .general) {
        self.history = history
        self.pasteboard = pasteboard
        // Start from the current state: whatever is already on the clipboard at
        // launch was copied while clipt wasn't watching.
        lastChangeCount = pasteboard.changeCount
        let (stream, continuation) = AsyncStream<PasteboardSnapshot>.makeStream()
        queue = continuation
        consumer = Task {
            for await snapshot in stream {
                do {
                    let result = try await history.ingest(snapshot)
                    Log.capture.debug("Ingested copy from \(snapshot.sourceBundleID ?? "unknown", privacy: .public): \(String(describing: result), privacy: .public)")
                } catch {
                    Log.capture.error("Ingest failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    func start() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: Self.interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        timer.tolerance = Self.interval / 5  // lets macOS coalesce wakeups
        RunLoop.main.add(timer, forMode: .common)  // keep firing while menus are open
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func check() {
        let changeCount = pasteboard.changeCount
        guard changeCount != lastChangeCount else { return }
        lastChangeCount = changeCount
        let source = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        queue.yield(PasteboardReader.snapshot(of: pasteboard, source: source))
    }

    deinit {
        queue.finish()
        consumer.cancel()
    }
}
