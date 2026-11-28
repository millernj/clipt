import Foundation

/// Rich text reduced to what a preview needs: blocks of styled runs. Built from
/// a copy's HTML, keeping meaning (code, emphasis, links) rather than the
/// page's exact CSS, which often depends on variables that only exist on the page.
public struct FormattedText: Sendable, Equatable {
    public var blocks: [Block]

    public init(blocks: [Block]) { self.blocks = blocks }

    public struct Block: Sendable, Equatable {
        public enum Kind: Sendable, Equatable {
            case paragraph
            case heading(level: Int)
            /// Preformatted code; its runs keep their whitespace exactly.
            case codeBlock
            /// `marker` is "•" for unordered lists or "1.", "2." … for ordered ones.
            case listItem(marker: String)
            case quote
        }

        public var kind: Kind
        public var runs: [Run]
        /// List nesting depth (0 outside lists).
        public var depth: Int

        public init(_ kind: Kind, runs: [Run], depth: Int = 0) {
            self.kind = kind
            self.runs = runs
            self.depth = depth
        }
    }

    public struct Run: Sendable, Equatable {
        public var text: String
        public var style: Style
        public var link: String?
        /// The first concrete font family the source asked for, if any.
        public var fontFamily: String?

        public init(_ text: String, style: Style = [], link: String? = nil, fontFamily: String? = nil) {
            self.text = text
            self.style = style
            self.link = link
            self.fontFamily = fontFamily
        }
    }

    public struct Style: OptionSet, Sendable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let bold = Style(rawValue: 1 << 0)
        public static let italic = Style(rawValue: 1 << 1)
        public static let underline = Style(rawValue: 1 << 2)
        public static let strikethrough = Style(rawValue: 1 << 3)
        /// Inline code (`like this`).
        public static let code = Style(rawValue: 1 << 4)
    }
}

extension FormattedText {
    /// Parses HTML from the pasteboard. Returns nil when it holds no visible text.
    init?(html data: Data) {
        guard let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            return nil
        }
        var builder = HTMLFormatter()
        builder.parse(html)
        let blocks = builder.finish()
        guard !blocks.isEmpty else { return nil }
        self.init(blocks: blocks)
    }
}

/// A forgiving HTML walker: no DOM, just a stack of open elements.
private struct HTMLFormatter {
    private struct Element {
        let name: String
        var style: FormattedText.Style = []
        var link: String?
        var fontFamily: String?
        /// Safari's `Apple-converted-space` spans hold no-break spaces that stand in
        /// for ordinary ones next to inline elements.
        var convertsSpaces = false
    }

    private var stack: [Element] = []
    private var blocks: [FormattedText.Block] = []
    private var runs: [FormattedText.Run] = []
    /// Counters for open ordered lists (nil entries are unordered lists).
    private var lists: [Int?] = []
    private var pendingMarker: String?
    private var skipDepth = 0  // inside <head>, <script>, <style> …

    static let skipped: Set<String> = ["head", "script", "style", "title", "noscript", "template", "svg"]
    static let blockElements: Set<String> = [
        "p", "div", "section", "article", "header", "footer", "main", "aside", "nav",
        "h1", "h2", "h3", "h4", "h5", "h6", "li", "pre", "blockquote", "ul", "ol",
        "table", "tr", "dl", "dt", "dd", "figure", "figcaption", "hr",
    ]
    static let voidElements: Set<String> = ["br", "hr", "img", "meta", "link", "input", "wbr", "col", "area", "base", "source"]

    // MARK: Parsing

    mutating func parse(_ html: String) {
        var index = html.startIndex
        var text = ""
        func flushText(_ me: inout HTMLFormatter) {
            if !text.isEmpty { me.appendText(TextExtraction.decodeEntities(text)); text = "" }
        }
        while index < html.endIndex {
            if html[index] == "<" {
                if html[index...].hasPrefix("<!--") {
                    flushText(&self)
                    index = html.range(of: "-->", range: index..<html.endIndex)?.upperBound ?? html.endIndex
                    continue
                }
                if let close = html.range(of: ">", range: index..<html.endIndex),
                   let tag = Tag(String(html[html.index(after: index)..<close.lowerBound])) {
                    flushText(&self)
                    handle(tag)
                    index = close.upperBound
                    continue
                }
            }
            text.append(html[index])
            index = html.index(after: index)
        }
        flushText(&self)
    }

    private mutating func handle(_ tag: Tag) {
        let name = tag.name
        if Self.skipped.contains(name) {
            if tag.isClosing { skipDepth = max(skipDepth - 1, 0) } else if !tag.isSelfClosing { skipDepth += 1 }
            return
        }
        guard skipDepth == 0 else { return }

        if tag.isClosing {
            close(name)
            return
        }
        if name == "br" {
            appendRaw("\n")
            return
        }
        if Self.blockElements.contains(name) { endBlock() }
        switch name {
        case "ul": lists.append(nil)
        case "ol": lists.append(Int(tag.attributes["start"] ?? "") ?? 1)
        case "li":
            if let counter = lists.last {
                if let counter {
                    pendingMarker = "\(counter)."
                    lists[lists.count - 1] = counter + 1
                } else {
                    pendingMarker = "•"
                }
            } else {
                pendingMarker = "•"
            }
        default: break
        }
        guard !Self.voidElements.contains(name), !tag.isSelfClosing else { return }
        stack.append(element(for: tag))
    }

    private mutating func close(_ name: String) {
        guard let position = stack.lastIndex(where: { $0.name == name }) else { return }
        if Self.blockElements.contains(name) || stack[position...].contains(where: { Self.blockElements.contains($0.name) }) {
            endBlock()
        }
        stack.removeSubrange(position...)
        if name == "ul" || name == "ol", !lists.isEmpty { lists.removeLast() }
    }

    private func element(for tag: Tag) -> Element {
        var element = Element(name: tag.name)
        element.convertsSpaces = tag.attributes["class"]?.split(separator: " ").contains("Apple-converted-space") == true
        switch tag.name {
        case "b", "strong": element.style.insert(.bold)
        case "i", "em", "cite", "dfn": element.style.insert(.italic)
        case "u", "ins": element.style.insert(.underline)
        case "s", "strike", "del": element.style.insert(.strikethrough)
        case "code", "kbd", "samp", "tt": element.style.insert(.code)
        case "a": element.link = tag.attributes["href"]
        case "h1", "h2", "h3", "h4", "h5", "h6", "th", "dt": element.style.insert(.bold)
        default: break
        }
        if let css = tag.attributes["style"] {
            let declarations = CSS.declarations(css)
            if let weight = declarations["font-weight"], weight == "bold" || weight == "bolder" || (Int(weight) ?? 0) >= 600 {
                element.style.insert(.bold)
            }
            if declarations["font-style"] == "italic" { element.style.insert(.italic) }
            if let family = declarations["font-family"] { element.fontFamily = CSS.concreteFamily(family) }
        }
        return element
    }

    // MARK: Building blocks

    private var inPre: Bool { stack.contains { $0.name == "pre" } }

    private var currentKind: FormattedText.Block.Kind {
        for element in stack.reversed() {
            switch element.name {
            case "pre": return .codeBlock
            case "h1", "h2", "h3", "h4", "h5", "h6":
                return .heading(level: Int(element.name.dropFirst()) ?? 1)
            case "li": return .listItem(marker: "")
            case "blockquote": return .quote
            default: continue
            }
        }
        return .paragraph
    }

    private var currentRunAttributes: (FormattedText.Style, String?, String?) {
        var style: FormattedText.Style = []
        var link: String?
        var family: String?
        for element in stack {
            style.formUnion(element.style)
            if element.link != nil { link = element.link }
            if element.fontFamily != nil { family = element.fontFamily }
        }
        if inPre { style.remove(.code) }  // the whole block is code already
        return (style, link, family)
    }

    private mutating func appendText(_ raw: String) {
        guard skipDepth == 0 else { return }
        if inPre {
            appendRaw(raw)
            return
        }
        if stack.last?.convertsSpaces == true {
            appendRaw(raw.replacingOccurrences(of: "\u{A0}", with: " "))
            return
        }
        // Collapse whitespace the way a browser does.
        var collapsed = raw.replacingOccurrences(of: #"[ \t\n\r\f]+"#, with: " ", options: .regularExpression)
        let atLineStart = runs.isEmpty || runs.last!.text.hasSuffix(" ") || runs.last!.text.hasSuffix("\n")
        if atLineStart, collapsed.hasPrefix(" ") { collapsed.removeFirst() }
        appendRaw(collapsed)
    }

    private mutating func appendRaw(_ text: String) {
        guard !text.isEmpty else { return }
        let (style, link, family) = currentRunAttributes
        let run = FormattedText.Run(text, style: style, link: link, fontFamily: family)
        if var last = runs.last, last.style == run.style, last.link == run.link, last.fontFamily == run.fontFamily {
            last.text += run.text
            runs[runs.count - 1] = last
        } else {
            runs.append(run)
        }
    }

    private mutating func endBlock() {
        defer { runs = [] }
        var kind = currentKind
        // Trim the block's edges (code blocks keep inner whitespace but lose the
        // newline that conventionally follows <pre>).
        if kind == .codeBlock {
            if let first = runs.first, first.text.hasPrefix("\n") { runs[0].text.removeFirst() }
            while let last = runs.last, last.text.hasSuffix("\n") {
                runs[runs.count - 1].text.removeLast()
                if runs[runs.count - 1].text.isEmpty { runs.removeLast() }
            }
        } else {
            while let first = runs.first, first.text.first?.isWhitespace == true {
                runs[0].text = String(first.text.drop { $0.isWhitespace })
                if runs[0].text.isEmpty { runs.removeFirst() }
            }
            while let last = runs.last, last.text.last?.isWhitespace == true {
                runs[runs.count - 1].text = String(last.text.reversed().drop { $0.isWhitespace }.reversed())
                if runs[runs.count - 1].text.isEmpty { runs.removeLast() }
            }
        }
        guard !runs.isEmpty else { return }
        if case .listItem = kind {
            kind = .listItem(marker: pendingMarker ?? "•")
            pendingMarker = nil
        }
        blocks.append(FormattedText.Block(kind, runs: runs, depth: max(lists.count - 1, 0)))
    }

    mutating func finish() -> [FormattedText.Block] {
        endBlock()
        return blocks
    }
}

/// One `<…>` tag.
private struct Tag {
    let name: String
    let isClosing: Bool
    let isSelfClosing: Bool
    let attributes: [String: String]

    init?(_ body: String) {
        var body = Substring(body)
        isClosing = body.hasPrefix("/")
        if isClosing { body = body.dropFirst() }
        isSelfClosing = body.hasSuffix("/")
        if isSelfClosing { body = body.dropLast() }
        let nameEnd = body.firstIndex { $0.isWhitespace } ?? body.endIndex
        let name = body[..<nameEnd].lowercased()
        guard let first = name.first, first.isLetter else { return nil }  // "<!doctype", "< 3" …
        self.name = name
        var attributes: [String: String] = [:]
        let pattern = /([A-Za-z_:][-A-Za-z0-9_:.]*)\s*(?:=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+)))?/
        for match in body[nameEnd...].matches(of: pattern) {
            let value = match.2 ?? match.3 ?? match.4 ?? ""
            attributes[match.1.lowercased()] = TextExtraction.decodeEntities(String(value))
        }
        self.attributes = attributes
    }
}

private enum CSS {
    static func declarations(_ css: String) -> [String: String] {
        var result: [String: String] = [:]
        for declaration in css.split(separator: ";") {
            let parts = declaration.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            let value = parts[1].replacingOccurrences(of: "!important", with: "")
            result[parts[0].trimmingCharacters(in: .whitespaces).lowercased()] = value.trimmingCharacters(in: .whitespaces)
        }
        return result
    }

    /// Families that say nothing about which font the source actually used.
    static let generic: Set<String> = [
        "serif", "sans-serif", "monospace", "cursive", "fantasy", "system-ui", "ui-sans-serif",
        "ui-serif", "ui-monospace", "ui-rounded", "-apple-system", "blinkmacsystemfont",
        "inherit", "initial", "unset", "revert", "emoji", "math",
    ]

    /// The first named family in a `font-family` list, skipping `var(…)` and generics.
    static func concreteFamily(_ list: String) -> String? {
        for candidate in list.split(separator: ",") {
            let name = candidate.trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if name.isEmpty || name.lowercased().hasPrefix("var(") || generic.contains(name.lowercased()) { continue }
            return name
        }
        return nil
    }
}
