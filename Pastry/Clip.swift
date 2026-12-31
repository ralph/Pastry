import Foundation

/// Where a clip was copied from.
struct SourceApp: Equatable, Sendable {
    let name: String?
    let bundleURL: URL?
}

/// One entry in the clipboard history.
///
/// `appName` and `appBundleURL` describe where the text was copied from; both
/// are optional because the frontmost application cannot always be identified.
struct Clip: Equatable, Identifiable, Sendable {
    /// Characters shown per row in the status menu. The bezel shows the full text.
    static let displayLength = 40

    /// How much of a clip the bezel draws.
    ///
    /// A clip can be megabytes, and the bezel re-renders on the main actor
    /// every time the selection moves — laying all of it out would stall the
    /// walk the user is in the middle of. Far more than fits the panel
    /// anyway.
    static let previewLength = 4_000

    /// Which clip this is, whatever its text says by now.
    ///
    /// The text cannot serve: it changes when the user edits the clip.
    let id: UUID
    let text: String
    let appName: String?
    let appBundleURL: URL?
    let date: Date

    init(id: UUID = UUID(), text: String, source: SourceApp?, date: Date) {
        self.id = id
        self.text = text
        self.appName = source?.name
        self.appBundleURL = source?.bundleURL
        self.date = date
    }

    /// Exactly the same clip, byte for byte. `String` calls an é in one piece
    /// and an e with an accent equal, but they are different things to paste,
    /// and an edit from one to the other has to be saved.
    static func == (a: Clip, b: Clip) -> Bool {
        a.id == b.id && a.date == b.date && a.appName == b.appName
            && a.appBundleURL == b.appBundleURL && a.text.hasSameBytes(as: b.text)
    }

    var source: SourceApp { SourceApp(name: appName, bundleURL: appBundleURL) }

    /// The clip as the bezel shows it: the real text, line breaks and all,
    /// but bounded.
    ///
    /// Bounded with `prefix`, which walks only as far as it takes rather
    /// than counting the whole string first.
    var previewText: String {
        let head = text.prefix(Self.previewLength)
        guard head.endIndex < text.endIndex else { return text }
        return String(head) + "…"
    }

    /// Whether a text has nothing to show, and so cannot be a clipping: it
    /// would occupy a history slot and draw an empty menu row.
    static func isBlank(_ text: String) -> Bool { text.allSatisfy(\.isWhitespace) }

    /// A single-line, length-capped rendering for menu rows.
    var displayText: String { singleLine(limit: Self.displayLength) }

    /// The text on one line, as `String.singleLine(limit:)` has it.
    func singleLine(limit: Int) -> String { text.singleLine(limit: limit) }
}

extension String {
    /// On one line, with every run of whitespace as one space.
    ///
    /// Stops reading as soon as it has one character more than it can show, so
    /// the cost is bounded by the limit rather than the clip size — this runs
    /// once per visible row every time the menu opens or the window's list
    /// scrolls, and a clip can hold megabytes of pasted text.
    func singleLine(limit: Int) -> String {
        var collapsed = ""
        collapsed.reserveCapacity(limit + 1)
        var pendingSpace = false
        var enoughBytes = limit + 1

        for character in self {
            if character.isWhitespace {
                // Leading whitespace is dropped; a run between words becomes
                // one space, emitted only once a word follows it.
                pendingSpace = !collapsed.isEmpty
                continue
            }
            if pendingSpace {
                collapsed.append(" ")
                pendingSpace = false
            }
            collapsed.append(character)
            // Counted on the string itself, never on an append tally: a
            // combining mark can join the character before it, so appends and
            // grapheme clusters are not one to one. Counting walks the string,
            // so not again before enough bytes have come in for the characters
            // that were missing the last time.
            if collapsed.utf8.count >= enoughBytes {
                let missing = limit + 1 - collapsed.count
                if missing <= 0 { break }
                enoughBytes = collapsed.utf8.count + missing
            }
        }

        guard collapsed.count > limit else { return collapsed }
        return String(collapsed.prefix(limit - 1)) + "…"
    }

    func hasSameBytes(as other: String) -> Bool {
        let result = utf8.withContiguousStorageIfAvailable { mine in
            other.utf8.withContiguousStorageIfAvailable { theirs in
                guard mine.count == theirs.count else { return false }
                guard let a = mine.baseAddress, let b = theirs.baseAddress else { return true }
                // Usually the very same storage, however long the text is.
                return a == b || memcmp(a, b, mine.count) == 0
            }
        }
        return (result ?? nil) ?? utf8.elementsEqual(other.utf8)
    }
}
