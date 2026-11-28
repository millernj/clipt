import Foundation

/// Plain text for previews and search, taken from whichever representation has it.
enum TextExtraction {
    static func text(from representations: [PasteboardType: Data]) -> String {
        if let data = representations[.string], let string = String(data: data, encoding: .utf8),
           !string.allSatisfy(\.isWhitespace) {
            return string
        }
        if let rtf = representations[.rtf], let string = fromRTF(rtf) { return string }
        if let html = representations[.html], let string = fromHTML(html) { return string }
        if let fileURL = representations[.fileURL], let string = String(data: fileURL, encoding: .utf8),
           let url = URL(string: string), url.isFileURL {
            return url.lastPathComponent
        }
        return ""
    }

    /// Extracts the visible text of an RTF document. AppKit's RTF reader would do
    /// this, but ClipCore stays AppKit-free, and text is all previews need.
    static func fromRTF(_ data: Data) -> String? {
        var reader = RTFTextReader(bytes: Array(data))
        return nonBlank(reader.read().trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// A deliberately simple tag stripper. `NSAttributedString`'s HTML importer
    /// needs WebKit on the main thread, which ClipCore can't assume.
    static func fromHTML(_ data: Data) -> String? {
        guard var html = String(data: data, encoding: .utf8) else { return nil }
        html = html.replacingOccurrences(
            of: #"(?is)<(script|style)\b.*?</\1\s*>"#, with: "", options: .regularExpression)
        html = html.replacingOccurrences(
            of: #"(?i)<(br|/p|/div|/li|/tr|/h[1-6])\b[^>]*>"#, with: "\n", options: .regularExpression)
        html = html.replacingOccurrences(of: #"<[^>]*>"#, with: "", options: .regularExpression)
        html = decodeEntities(html)
        html = html.replacingOccurrences(of: #"[ \t\u{A0}]+"#, with: " ", options: .regularExpression)
        html = html.replacingOccurrences(of: #" *\n[\n ]*"#, with: "\n", options: .regularExpression)
        return nonBlank(html.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{A0}",
    ]

    static func decodeEntities(_ s: String) -> String {
        let regex = /&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);/
        return s.replacing(regex) { match in
            let name = String(match.1)
            if name.hasPrefix("#x") || name.hasPrefix("#X") {
                return UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.0)
            }
            if name.hasPrefix("#") {
                return UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String($0) } ?? String(match.0)
            }
            return namedEntities[name] ?? String(match.0)
        }
    }

    private static func nonBlank(_ s: String) -> String? {
        s.allSatisfy(\.isWhitespace) ? nil : s
    }
}

/// Walks RTF control words and groups, keeping only body text.
private struct RTFTextReader {
    let bytes: [UInt8]
    var index = 0
    var output: [UInt8] = []       // pending CP1252 bytes from text and \'hh
    var result = ""
    /// Per-group state: whether the group's text is skipped, and the \uc count.
    var stack: [(skip: Bool, uc: Int)] = [(false, 1)]
    var highSurrogate: UInt32?      // first half of a UTF-16 pair from the previous code unit
    var pendingSkip = 0             // fallback bytes to drop after \uN

    /// Groups whose contents aren't body text.
    static let destinations: Set<String> = [
        "fonttbl", "colortbl", "stylesheet", "info", "pict", "header", "footer",
        "headerl", "headerr", "footerl", "footerr", "listtable", "listoverridetable",
        "rsidtbl", "generator", "xmlnstbl", "themedata", "datastore", "latentstyles",
    ]

    init(bytes: [UInt8]) { self.bytes = bytes }

    var skipping: Bool { stack.last?.skip ?? false }

    mutating func flush() {
        if !output.isEmpty {
            result += String(bytes: output, encoding: .windowsCP1252) ?? ""
            output.removeAll()
        }
    }

    mutating func emit(_ byte: UInt8) {
        guard !skipping else { return }
        if pendingSkip > 0 { pendingSkip -= 1; return }
        output.append(byte)
    }

    mutating func emit(_ string: String) {
        guard !skipping else { return }
        flush()
        result += string
    }

    mutating func read() -> String {
        while index < bytes.count {
            let byte = bytes[index]
            index += 1
            switch byte {
            case UInt8(ascii: "{"):
                stack.append(stack.last ?? (false, 1))
            case UInt8(ascii: "}"):
                if stack.count > 1 { stack.removeLast() }
            case UInt8(ascii: "\\"):
                readControl()
            case 0x0D, 0x0A:
                break  // raw line breaks are formatting, not text
            default:
                emit(byte)
            }
        }
        flush()
        return result
    }

    mutating func readControl() {
        guard index < bytes.count else { return }
        let first = bytes[index]
        // Control symbols.
        if !isLetter(first) {
            index += 1
            switch first {
            case UInt8(ascii: "\\"), UInt8(ascii: "{"), UInt8(ascii: "}"):
                emit(first)
            case UInt8(ascii: "'"):
                if index + 2 <= bytes.count,
                   let value = UInt8(String(decoding: bytes[index..<index + 2], as: UTF8.self), radix: 16) {
                    emit(value)
                }
                index += 2
            case UInt8(ascii: "*"):
                stack[stack.count - 1].skip = true  // unknown destination: ignore the group
            case UInt8(ascii: "~"):
                emit("\u{A0}")
            case 0x0D, 0x0A:
                emit("\n")
            default:
                break
            }
            return
        }
        // Control word: letters, optional signed number, optional single space.
        let start = index
        while index < bytes.count, isLetter(bytes[index]) { index += 1 }
        let word = String(decoding: bytes[start..<index], as: UTF8.self)
        let numberStart = index
        if index < bytes.count, bytes[index] == UInt8(ascii: "-") { index += 1 }
        while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) { index += 1 }
        let parameter = Int(String(decoding: bytes[numberStart..<index], as: UTF8.self))
        if index < bytes.count, bytes[index] == UInt8(ascii: " ") { index += 1 }

        if Self.destinations.contains(word) {
            stack[stack.count - 1].skip = true
            return
        }
        switch word {
        case "par", "line", "row": emit("\n")
        case "tab", "cell": emit("\t")
        case "uc": stack[stack.count - 1].uc = parameter ?? 1
        case "u":
            guard var value = parameter else { return }
            if value < 0 { value += 65_536 }  // RTF writes UTF-16 units as signed 16-bit
            switch value {
            case 0xD800...0xDBFF:
                highSurrogate = UInt32(value)  // first half of a pair; wait for the second
            case 0xDC00...0xDFFF:
                if let high = highSurrogate,
                   let scalar = Unicode.Scalar(0x10000 + ((high - 0xD800) << 10) + (UInt32(value) - 0xDC00)) {
                    emit(String(scalar))
                }
                highSurrogate = nil
            default:
                if let scalar = Unicode.Scalar(UInt32(value)) { emit(String(scalar)) }
            }
            if !skipping { pendingSkip = stack.last?.uc ?? 1 }
        default: break
        }
    }

    func isLetter(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte) || (UInt8(ascii: "A")...UInt8(ascii: "Z")).contains(byte)
    }
}
