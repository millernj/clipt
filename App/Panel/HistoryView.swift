import ClipCore
import SwiftUI

/// Search field, results list and a key hint footer.
struct HistoryView: View {
    @Bindable var model: PanelModel
    /// Called when a row is clicked.
    var onChoose: (ClipItem) -> Void
    /// Called from the copy-only hint to ask for Accessibility permission.
    var onEnablePaste: () -> Void

    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            HStack(spacing: 0) {
                results
                    .frame(width: 380)
                Divider()
                PreviewView(item: model.selectedItem, preview: model.preview)
            }
            Divider()
            footer
        }
        .clipShape(RoundedRectangle(cornerRadius: PanelController.cornerRadius, style: .continuous))
        // Runs on first appearance and on every request, whichever order
        // SwiftUI's first render and the panel becoming key happen in.
        .task(id: model.focusRequest) { searchFocused = true }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search clipboard history", text: $model.query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
        }
        .font(.title3)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var results: some View {
        if model.items.isEmpty {
            Text(model.query.isEmpty ? "No clipboard history yet" : "No matches")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { index, item in
                            HistoryRow(item: item, position: index + 1, isSelected: item.id == model.selectedID)
                                .id(item.id)
                                .contentShape(Rectangle())
                                .onTapGesture { onChoose(item) }
                        }
                    }
                    .padding(6)
                }
                .onChange(of: model.selectedID) { _, id in
                    guard let id else { return }
                    proxy.scrollTo(id)
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            hint("↩", model.canPaste ? "Paste" : "Copy")
            hint("⌥↩", "Plain text")
            hint("⌘P", "Pin")
            hint("⌘⌫", "Delete")
            Spacer()
            if !model.canPaste {
                Button("Enable auto-paste…", action: onEnablePaste)
                    .buttonStyle(.link)
                    .help("Grant Accessibility permission so clipt can paste into the app you're using.")
            }
            hint("esc", "Close")
            if let hotkey = model.hotkey {
                hint(hotkey, "Open/close")
                    .help("Change this shortcut in Settings (⌘,).")
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key).fontWeight(.semibold)
            Text(label)
        }
    }
}

private struct HistoryRow: View {
    let item: ClipItem
    let position: Int
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: ClipItemDisplay.symbol(for: item))
                .frame(width: 18)
                .foregroundStyle(item.isPinned ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            Text(ClipItemDisplay.title(for: item, maxLength: 200))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            if let icon = ClipItemDisplay.sourceAppIcon(for: item) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 16, height: 16)
                    .help(ClipItemDisplay.sourceAppName(for: item) ?? "")
            }
            Text(ClipItemDisplay.relativeTime(for: item))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(minWidth: 48, alignment: .trailing)
            Text(position <= 9 ? "⌘\(position)" : "")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(width: 24, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isSelected ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear)))
    }
}
