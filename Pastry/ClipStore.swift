import Foundation

/// The clipboard history, newest first.
///
/// Every rule about what the *list* contains lives here: duplicates move to the
/// top rather than piling up, clips with nothing to show are never stored, and
/// the list is capped. Nothing in here touches AppKit or the pasteboard, so it
/// is all directly testable.
@MainActor
final class ClipStore {
    private(set) var clips: [Clip] = []

    /// How soon a change needs to reach disk.
    enum Urgency {
        /// Can wait for a quiet moment.
        case routine
        /// Must be written now. Removing clips is the user deleting
        /// something; leaving it in a buffer means a crash or a force quit in
        /// the next couple of seconds brings it back.
        case immediate
    }

    /// Fires after any change to the list, so the history can be written.
    /// Not fired by `load(_:)`, which is where the list came from.
    var onChange: ((Urgency) -> Void)?

    /// How many clips to keep. Lowering it discards the oldest immediately.
    ///
    /// Clamped at zero: a negative count would make `trim()` remove more clips
    /// than the list holds, which traps. Feature 8 binds this to a Preferences
    /// control, so the value stops being under this file's control.
    var rememberCount: Int {
        didSet {
            // Assigning inside didSet does not re-run it — this is a plain
            // class, not an @Observable one — so everything below has to be
            // reachable in this one pass.
            rememberCount = max(0, rememberCount)
            guard rememberCount != oldValue else { return }

            let before = clips.count
            trim()
            // Lowering this deletes the oldest clips, and a deletion is
            // immediate like every other: a force quit before the next quiet
            // moment would bring them back. Raising it deletes nothing.
            onChange?(clips.count < before ? .immediate : .routine)
        }
    }

    init(rememberCount: Int = 40) {
        self.rememberCount = max(0, rememberCount)
    }

    var count: Int { clips.count }

    func clip(at index: Int) -> Clip? {
        clips.indices.contains(index) ? clips[index] : nil
    }

    /// The newest clips whose text contains `query`, case-insensitively.
    ///
    /// Matches the stored text rather than the row's display text, so a phrase
    /// split across a line break still matches, and a long clip matches on
    /// words past the forty characters a row can show.
    func search(_ query: String, limit: Int) -> [Clip] {
        let matches = query.isEmpty
            ? clips
            : clips.filter { $0.text.localizedCaseInsensitiveContains(query) }
        return Array(matches.prefix(limit))
    }

    /// Inserts at the top. Text already in the history moves up instead of
    /// being duplicated, carrying the newer app and timestamp with it.
    ///
    /// Clips whose display text is empty — blank or whitespace only — are
    /// rejected: they would occupy a history slot and draw an empty menu row.
    func add(_ clip: Clip) {
        guard !clip.displayText.isEmpty else { return }
        clips.removeAll { $0.text == clip.text }
        clips.insert(clip, at: 0)
        trim()
        onChange?(.routine)
    }

    /// Where a clip is now, by the text identity the rest of the store uses.
    ///
    /// For a caller holding a clip it read earlier and needing to know what
    /// moved underneath it since.
    func firstIndex(of clip: Clip) -> Int? {
        clips.firstIndex { $0.text == clip.text }
    }

    /// Removes a clip from the history.
    ///
    /// Identified by text, like `moveToTop(_:)` and for the same reason: the
    /// caller is acting on a clip it read earlier, and capture continues in
    /// the meantime, so the position it saw may now hold something else. A
    /// clip that is no longer there is not an error — it may have been
    /// trimmed away or already removed.
    func remove(_ clip: Clip) {
        guard let index = clips.firstIndex(where: { $0.text == clip.text }) else { return }
        clips.remove(at: index)
        onChange?(.immediate)
    }

    /// Moves a clip already in the history to the top, keeping its source app
    /// and date.
    ///
    /// Identified by text, the same identity `add(_:)` deduplicates on, rather
    /// than by position: the caller may be acting on a list that has shifted
    /// since it read it. Choosing a clip is also not copying it afresh — the
    /// bezel shows when the text was first copied, so re-adding it through
    /// `add(_:)`, which stamps the current date, would be wrong.
    func moveToTop(_ clip: Clip) {
        guard let index = clips.firstIndex(where: { $0.text == clip.text }) else { return }
        let existing = clips.remove(at: index)
        clips.insert(existing, at: 0)
        onChange?(.routine)
    }

    func clear() {
        clips.removeAll()
        onChange?(.immediate)
    }

    /// Replaces the history with what was read from disk.
    ///
    /// Deliberately silent: this *is* the saved state, so announcing it would
    /// only schedule a write of what was just read.
    func load(_ clips: [Clip]) {
        self.clips = clips
        trim()
    }

    /// Joins every clip, oldest first, into one new clip at the top, and
    /// hands it back so the caller can put it on the pasteboard. Nil when
    /// there was nothing to join.
    ///
    /// Below two clips there is nothing to join, and merging anyway would
    /// replace the lone clip's source app and timestamp with Pastry's own —
    /// losing attribution the bezel displays, in exchange for nothing.
    /// Announces through `add(_:)` rather than itself, so one merge is one
    /// change rather than two.
    @discardableResult
    func merge() -> Clip? {
        guard clips.count > 1 else { return nil }
        let merged = Clip(
            text: clips.reversed().map(\.text).joined(separator: "\n"),
            appName: "Pastry",
            appBundleURL: nil,
            date: Date()
        )
        add(merged)
        return merged
    }

    private func trim() {
        guard clips.count > rememberCount else { return }
        clips.removeLast(clips.count - rememberCount)
    }
}
