import Foundation

/// One search term, ready to be looked for in many clippings.
///
/// Answers exactly what Foundation's search answers, only sooner where that is
/// easy: a term and a text that are both plain ASCII need no Unicode rules,
/// and a clipping of several megabytes is usually a log or code. Foundation
/// takes long enough over one of those to be felt at every keystroke.
struct TextSearch: Equatable, Sendable {
    enum Rule: Sendable {
        /// Ignores case, but not accents.
        case ignoringCase
        /// Ignores case and accents, as every search on the Mac does.
        case standard
    }

    private let term: String
    private let rule: Rule
    /// The term's bytes in lower case, or nil if the short way is not open to
    /// it.
    private let ascii: [UInt8]?

    init(_ term: some StringProtocol, _ rule: Rule) {
        self.term = String(term)
        self.rule = rule
        let isPlain = !term.isEmpty && term.utf8.allSatisfy { (0x20...0x7E).contains($0) }
        ascii = isPlain && !Self.hasOwnCaseRules(.current) ? term.utf8.map(Self.lowercased) : nil
    }

    func matches(_ text: String) -> Bool {
        if let ascii, let answer = Self.find(ascii, in: text) { return answer }
        return switch rule {
        case .ignoringCase: text.localizedCaseInsensitiveContains(term)
        case .standard: text.localizedStandardContains(term)
        }
    }

    /// Where I and i are two different letters, even in ASCII.
    private static func hasOwnCaseRules(_ locale: Locale) -> Bool {
        ["tr", "az"].contains(locale.language.languageCode?.identifier)
    }

    private static func lowercased(_ byte: UInt8) -> UInt8 {
        (0x41...0x5A).contains(byte) ? byte | 0x20 : byte
    }

    /// - Returns: nil if something other than ASCII came up before the answer
    ///   did. Up to and including the byte after a match: that could be an
    ///   accent, which belongs to the letter before it.
    private static func find(_ term: [UInt8], in text: String) -> Bool? {
        let utf8 = text.utf8
        let bytes = utf8.span
        let first = term[0]
        for start in bytes.indices {
            let byte = bytes[start]
            guard byte < 0x80 else { return nil }
            guard lowercased(byte) == first, start + term.count <= bytes.count else { continue }

            var matched = 1
            while matched < term.count, lowercased(bytes[start + matched]) == term[matched] { matched += 1 }
            guard matched == term.count else { continue }
            let next = start + matched
            return next == bytes.count || bytes[next] < 0x80 ? true : nil
        }
        return false
    }
}
