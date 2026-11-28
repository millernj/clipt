import AppKit
import ClipCore

/// Turns `FormattedText` into an attributed string for the preview pane.
@MainActor
enum FormattedTextRenderer {
    static let baseSize = NSFont.systemFontSize

    static func render(_ text: FormattedText) -> NSAttributedString {
        let result = NSMutableAttributedString()
        for (index, block) in text.blocks.enumerated() {
            if index > 0 { result.append(NSAttributedString(string: "\n")) }
            result.append(render(block))
        }
        return result
    }

    private static func render(_ block: FormattedText.Block) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.paragraphSpacing = 6
        var sizeScale: CGFloat = 1
        let output = NSMutableAttributedString()

        switch block.kind {
        case .paragraph:
            break
        case .heading(let level):
            sizeScale = [1: 1.5, 2: 1.3, 3: 1.15][level] ?? 1.05
            paragraph.paragraphSpacingBefore = 4
        case .codeBlock:
            let box = fullWidthBlock()
            box.backgroundColor = codeBackground
            box.setWidth(8, type: .absoluteValueType, for: .padding)
            box.setWidth(2, type: .absoluteValueType, for: .margin)
            paragraph.textBlocks = [box]
        case .listItem(let marker):
            let indent = CGFloat(18 + block.depth * 18)
            paragraph.headIndent = indent
            paragraph.firstLineHeadIndent = indent - 14
            paragraph.tabStops = [NSTextTab(textAlignment: .left, location: indent)]
            paragraph.paragraphSpacing = 2
            output.append(NSAttributedString(string: marker + "\t", attributes: [
                .font: NSFont.systemFont(ofSize: baseSize),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]))
        case .quote:
            let box = fullWidthBlock()
            box.setWidth(3, type: .absoluteValueType, for: .border, edge: .minX)
            box.setBorderColor(.tertiaryLabelColor, for: .minX)
            box.setWidth(10, type: .absoluteValueType, for: .padding, edge: .minX)
            paragraph.textBlocks = [box]
        }

        let isCodeBlock = block.kind == .codeBlock
        for run in block.runs {
            output.append(NSAttributedString(
                string: run.text,
                attributes: attributes(for: run, scale: sizeScale, inCodeBlock: isCodeBlock, quote: block.kind == .quote)))
        }
        output.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: output.length))
        return output
    }

    private static func attributes(
        for run: FormattedText.Run, scale: CGFloat, inCodeBlock: Bool, quote: Bool
    ) -> [NSAttributedString.Key: Any] {
        let size = baseSize * scale
        var font: NSFont
        if inCodeBlock || run.style.contains(.code) {
            font = .monospacedSystemFont(ofSize: size * 0.92, weight: .regular)
        } else if let family = run.fontFamily, let installed = installedFont(family: family, size: size) {
            font = installed
        } else {
            font = .systemFont(ofSize: size)
        }
        let manager = NSFontManager.shared
        if run.style.contains(.bold) { font = manager.convert(font, toHaveTrait: .boldFontMask) }
        if run.style.contains(.italic) { font = manager.convert(font, toHaveTrait: .italicFontMask) }

        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: quote ? NSColor.secondaryLabelColor : NSColor.labelColor,
        ]
        if run.style.contains(.code), !inCodeBlock {
            attributes[.backgroundColor] = codeBackground
        }
        if run.style.contains(.underline) { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if run.style.contains(.strikethrough) { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if run.link != nil {
            attributes[.foregroundColor] = NSColor.linkColor
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        return attributes
    }

    /// Without an explicit width a text block shrinks to its narrowest content,
    /// which lays code out one character per line.
    private static func fullWidthBlock() -> NSTextBlock {
        let block = NSTextBlock()
        block.setValue(100, type: .percentageValueType, for: .width)
        return block
    }

    private static var codeBackground: NSColor {
        NSColor.labelColor.withAlphaComponent(0.09)
    }

    private static var familyLookup: [String: String] = {
        Dictionary(NSFontManager.shared.availableFontFamilies.map { ($0.lowercased(), $0) },
                   uniquingKeysWith: { first, _ in first })
    }()

    /// The source's font when it's installed on this Mac.
    private static func installedFont(family: String, size: CGFloat) -> NSFont? {
        guard let name = familyLookup[family.lowercased()] else { return nil }
        return NSFontManager.shared.font(withFamily: name, traits: [], weight: 5, size: size)
    }
}
