import AppKit
import ClipCore
import SwiftUI

/// The right-hand pane: the selected item's full content plus its details.
struct PreviewView: View {
    let item: ClipItem?
    let preview: Preview?

    var body: some View {
        if let item {
            VStack(spacing: 0) {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                details(for: item)
            }
        } else {
            Text("Nothing selected")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch preview {
        case nil:
            Color.clear  // loading; usually too quick to notice
        case .text(let text, let truncated):
            ReadOnlyTextView(text: NSAttributedString(string: text, attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: NSFont.smallSystemFontSize + 1, weight: .regular),
                .foregroundColor: NSColor.labelColor,
            ]), truncated: truncated)
        case .richText(let attributed, let truncated):
            ReadOnlyTextView(text: attributed, truncated: truncated)
        case .image(let image, _):
            Image(decorative: image, scale: NSScreen.main?.backingScaleFactor ?? 2)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: CGFloat(image.width), maxHeight: CGFloat(image.height))
                .padding(16)
        case .file(let url):
            FilePreview(url: url)
        case .unavailable:
            Text("No preview available")
                .foregroundStyle(.secondary)
        }
    }

    private func details(for item: ClipItem) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            if let app = ClipItemDisplay.sourceAppName(for: item) {
                row("Source", app)
            }
            row("Copied", item.createdAt.formatted(date: .abbreviated, time: .shortened))
            if item.lastUsedAt != item.createdAt {
                row("Last used", item.lastUsedAt.formatted(date: .abbreviated, time: .shortened))
            }
            if case .image(_, let size) = preview {
                row("Dimensions", "\(Int(size.width)) × \(Int(size.height))")
            }
            row("Size", ByteCountFormatter.string(fromByteCount: Int64(item.byteSize), countStyle: .file))
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func row(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            Text(value).lineLimit(1).truncationMode(.middle)
        }
    }
}

private struct FilePreview: View {
    let url: URL

    var body: some View {
        let exists = FileManager.default.fileExists(atPath: url.path)
        VStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 96, height: 96)
                .opacity(exists ? 1 : 0.4)
            Text(url.lastPathComponent)
                .font(.headline)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            Text(url.deletingLastPathComponent().path)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
            if !exists {
                Label("File no longer exists", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .padding(16)
    }
}

/// Scrollable, non-selectable text. Non-selectable so the keyboard stays with
/// the search field and the panel's key commands.
private struct ReadOnlyTextView: NSViewRepresentable {
    let text: NSAttributedString
    let truncated: Bool

    func makeNSView(context: Context) -> NSScrollView {
        // TextKit 1: code-block and quote backgrounds use NSTextBlock, which
        // TextKit 2 doesn't draw.
        let textView = NSTextView(usingTextLayoutManager: false)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        let scrollView = NSScrollView()
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.autohidesScrollers = true
        textView.isEditable = false
        textView.isSelectable = false
        textView.drawsBackground = false
        textView.textContainerInset = NSSize(width: 12, height: 12)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let display = NSMutableAttributedString(attributedString: text)
        if truncated {
            display.append(NSAttributedString(string: "\n\n… preview truncated", attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]))
        }
        textView.textStorage?.setAttributedString(display)
        textView.scrollToBeginningOfDocument(nil)
    }
}
