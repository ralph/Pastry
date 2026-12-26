import Foundation

/// The window's search: every word has to occur in the text or in the name of
/// the application it was copied from, in any order. "terminal curl" finds
/// the curl commands copied from Terminal.
struct ClipSearch: Sendable {
    private let words: [Substring]

    /// Nil when there is nothing to look for.
    init?(_ query: String) {
        words = query.split(whereSeparator: \.isWhitespace)
        if words.isEmpty { return nil }
    }

    func matches(_ clip: Clip) -> Bool {
        words.allSatisfy { word in
            // Ignores case and accents, as every search on the Mac does.
            clip.appName?.localizedStandardContains(word) == true
                || clip.text.localizedStandardContains(word)
        }
    }

    /// Off the caller's actor: a thousand clippings, some of them megabytes
    /// long, take longer than a keystroke should.
    ///
    /// - Returns: nil when the task was cancelled on the way.
    @concurrent
    func ids(in clips: [Clip]) async -> Set<Clip.ID>? {
        var found: Set<Clip.ID> = []
        for clip in clips {
            if Task.isCancelled { return nil }
            if matches(clip) { found.insert(clip.id) }
        }
        return Task.isCancelled ? nil : found
    }
}
