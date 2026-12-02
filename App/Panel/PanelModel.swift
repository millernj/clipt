import ClipCore
import Foundation
import Observation

/// State for the history panel: the query, its results and the selection.
@MainActor
@Observable
final class PanelModel {
    static let resultLimit = 200

    var query = "" {
        didSet { if query != oldValue { reload(resetSelection: true) } }
    }
    private(set) var items: [ClipItem] = []
    var selectedID: ClipItem.ID? {
        didSet { if selectedID != oldValue { loadPreview() } }
    }
    /// The preview for `selectedID`, or nil while it loads.
    private(set) var preview: Preview?
    /// Bumped once the panel is key, so the view can focus the search field.
    private(set) var focusRequest = 0
    /// Whether choosing an item pastes it (Accessibility granted) or only copies.
    var canPaste = false
    /// The current open-history shortcut (such as ⇧⌘V), or nil when none is set.
    var hotkey: String?

    @ObservationIgnored private let history: ClipHistory
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var previewTask: Task<Void, Never>?

    init(history: ClipHistory) {
        self.history = history
    }

    var selectedItem: ClipItem? {
        items.first { $0.id == selectedID }
    }

    /// Call after the panel is key; focus requests made earlier are ignored by AppKit.
    func requestSearchFocus() {
        focusRequest += 1
    }

    func panelWillOpen() {
        if query.isEmpty { reload(resetSelection: true) } else { query = "" }
    }

    /// Re-runs the current query. Keeps the selection when the item is still there.
    func reload(resetSelection: Bool = false) {
        loadTask?.cancel()
        let query = query
        loadTask = Task { [history] in
            do {
                let results = try await history.search(query, limit: Self.resultLimit)
                guard !Task.isCancelled else { return }
                items = results
                if resetSelection || !results.contains(where: { $0.id == selectedID }) {
                    selectedID = results.first?.id
                }
            } catch {
                Log.app.error("Search failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func loadPreview() {
        previewTask?.cancel()
        preview = nil
        guard let item = selectedItem else { return }
        previewTask = Task { [history] in
            do {
                let content = try await history.content(of: item.id)
                let preview = await Preview.make(for: item, content: content)
                guard !Task.isCancelled else { return }
                self.preview = preview
            } catch {
                guard !Task.isCancelled else { return }
                self.preview = .unavailable
            }
        }
    }

    func moveSelection(by offset: Int) {
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.id == selectedID } ?? -1
        let next = min(max(current + offset, 0), items.count - 1)
        selectedID = items[next].id
    }

    /// The item at a 1-based visible position (for ⌘1–⌘9).
    func item(atPosition position: Int) -> ClipItem? {
        items.indices.contains(position - 1) ? items[position - 1] : nil
    }
}
