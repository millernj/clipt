import AppKit
import ClipCore
import ImageIO

/// What the preview pane shows for the selected item.
enum Preview {
    case text(String, truncated: Bool)
    case richText(NSAttributedString, truncated: Bool)
    case image(CGImage, pixelSize: CGSize)
    case file(URL)
    case unavailable

    /// Longer text is cut here; rendering megabytes of text makes the panel sluggish.
    static let maxCharacters = 20_000
    /// Images are downscaled to at most this many pixels on the long side.
    static let maxImagePixels = 1_600

    /// Builds the preview for an item's content. Image decoding runs off the main actor.
    @MainActor
    static func make(for item: ClipItem, content: ClipContent) async -> Preview {
        let data = content.representations
        switch item.kind {
        case .image:
            guard let png = data[.png] else { return .unavailable }
            guard let decoded = await Task.detached(priority: .userInitiated, operation: { decodeImage(png) }).value
            else { return .unavailable }
            return .image(decoded.image, pixelSize: decoded.pixelSize)
        case .file:
            guard let raw = data[.fileURL], let string = String(data: raw, encoding: .utf8),
                  let url = URL(string: string)
            else { return .unavailable }
            return .file(url)
        case .richText:
            if let formatted = content.formatted {
                let rendered = FormattedTextRenderer.render(formatted)
                return rendered.length > maxCharacters
                    ? .richText(rendered.attributedSubstring(from: NSRange(location: 0, length: maxCharacters)), truncated: true)
                    : .richText(rendered, truncated: false)
            }
            if let rich = richText(from: data) { return rich }
            return plain(content.text)
        case .text:
            return plain(content.text)
        }
    }

    private static func plain(_ text: String) -> Preview {
        text.count > maxCharacters
            ? .text(String(text.prefix(maxCharacters)), truncated: true)
            : .text(text, truncated: false)
    }

    /// RTF (for copies without HTML) rendered with its fonts and styles but the
    /// panel's text color, since copied RTF usually hard-codes black text that
    /// vanishes in dark mode.
    @MainActor
    private static func richText(from data: [PasteboardType: Data]) -> Preview? {
        guard let rtf = data[.rtf], rtf.count < 2_000_000,
              let attributed = NSMutableAttributedString(rtf: rtf, documentAttributes: nil)
        else { return nil }
        let full = NSRange(location: 0, length: attributed.length)
        attributed.removeAttribute(.foregroundColor, range: full)
        attributed.removeAttribute(.backgroundColor, range: full)
        attributed.addAttribute(.foregroundColor, value: NSColor.labelColor, range: full)
        if attributed.length > maxCharacters {
            return .richText(attributed.attributedSubstring(from: NSRange(location: 0, length: maxCharacters)), truncated: true)
        }
        return .richText(attributed, truncated: false)
    }

    private struct DecodedImage: Sendable {
        let image: CGImage
        let pixelSize: CGSize
    }

    private nonisolated static func decodeImage(_ data: Data) -> DecodedImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxImagePixels,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return DecodedImage(image: image, pixelSize: CGSize(width: width, height: height))
    }
}
