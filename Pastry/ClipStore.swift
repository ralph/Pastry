import Foundation
import Observation

/// The clipboard history, newest first.
///
/// Every rule about what the *list* contains lives here: duplicates move to the
/// top rather than piling up, clips with nothing to show are never stored, and
/// the list is capped. Nothing in here touches AppKit or the pasteboard, so it
/// is all directly testable.
@MainActor
@Observable
final class ClipStore {
    private(set) var clips: [Clip] = []

    /// Fires after any change to the list, so the history can be written.
    /// Not fired by `load(_:)`, which is where the list came from.
    @ObservationIgnored var onChange: (() -> Void)?

    /// How many clips to keep. Lowering it discards the oldest immediately.
    ///
    /// Clamped at zero: a negative count would make `trim()` remove more clips
    /// than the list holds, which traps. Feature 8 binds this to a Preferences
    /// control, so the value stops being under this file's control.
    ///
    /// Not observed, because the assignment in `didSet` would then go through
    /// the observed setter and run it again, without end.
    @ObservationIgnored var rememberCount: Int {
        didSet {
            // Assigning inside didSet does not re-run it, so everything below
            // has to be reachable in this one pass.
            rememberCount = max(0, rememberCount)
            guard rememberCount != oldValue else { return }

            trim()
            onChange?()
        }
    }

    init(rememberCount: Int = Preferences.defaultRememberCount) {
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
        guard !query.isEmpty else { return Array(clips.prefix(limit)) }
        let search = TextSearch(query, .ignoringCase)
        // By hand, because a lazy filter would look at the clips twice: once
        // to find where the limit falls and once to collect them.
        var matches: [Clip] = []
        for clip in clips where matches.count < limit {
            if search.matches(clip.text) { matches.append(clip) }
        }
        return matches
    }

    /// Inserts at the top. Text already in the history moves up instead of
    /// being duplicated, carrying the newer app and timestamp with it. It
    /// stays the same clip, so whoever is showing it does not lose it.
    ///
    /// Blank text is refused; see `Clip.isBlank(_:)`.
    func add(_ clip: Clip) {
        guard !Clip.isBlank(clip.text) else { return }
        let existing = clips.firstIndex { $0.text == clip.text }.map { clips.remove(at: $0) }
        clips.insert(
            Clip(id: existing?.id ?? clip.id, text: clip.text, source: clip.source, date: clip.date),
            at: 0
        )
        trim()
        onChange?()
    }

    /// Replaces a clip's text, keeping its place, its source app and its date.
    ///
    /// Text another clip already has makes the two one, as copying it would:
    /// the edited clip stays and the other goes. Text with nothing to show is
    /// refused, by the rule `add(_:)` has.
    ///
    /// A clip that has left the history while it was being edited — trimmed
    /// or cleared away — comes back at the top. Losing what the user just
    /// typed would be worse than bringing back a clip.
    func replaceText(of clip: Clip, with text: String) {
        let current = firstIndex(of: clip).map { clips[$0] }
        let edited = Clip(
            id: clip.id, text: text, source: (current ?? clip).source, date: (current ?? clip).date
        )
        guard !Clip.isBlank(text), edited != current else { return }

        clips.removeAll { $0.text == text && $0.id != clip.id }
        guard let index = firstIndex(of: clip) else { return add(edited) }
        clips[index] = edited
        onChange?()
    }

    /// Where a clip is now, whatever its text says by now.
    ///
    /// For a caller holding a clip it read earlier: capture continues in the
    /// meantime, so the position it saw may hold something else.
    func firstIndex(of clip: Clip) -> Int? {
        clips.firstIndex { $0.id == clip.id }
    }

    /// Removes a clip from the history.
    ///
    /// A clip that is no longer there is not an error — it may have been
    /// trimmed away or already removed.
    func remove(_ clip: Clip) {
        guard let index = firstIndex(of: clip) else { return }
        clips.remove(at: index)
        onChange?()
    }

    /// Removes several at once, so that they are written, and announced, once.
    func remove(_ ids: Set<Clip.ID>) {
        let kept = clips.filter { !ids.contains($0.id) }
        guard kept.count < clips.count else { return }
        clips = kept
        onChange?()
    }

    /// Moves a clip already in the history to the top, keeping its source app
    /// and date.
    ///
    /// Choosing a clip is not copying it afresh — the bezel shows when the
    /// text was first copied, so re-adding it through `add(_:)`, which stamps
    /// the current date, would be wrong.
    ///
    /// Already at the top is not a move, so nothing is announced: that is
    /// what lets `ClipChoice.choose` promote a clip on both sides of a paste
    /// and pay for the second call only when something arrived in between.
    func moveToTop(_ clip: Clip) {
        guard let index = firstIndex(of: clip) else { return }
        guard index != 0 else { return }
        let existing = clips.remove(at: index)
        clips.insert(existing, at: 0)
        onChange?()
    }

    func clear() {
        clips.removeAll()
        onChange?()
    }

    /// Replaces the history with what was read from disk.
    ///
    /// Deliberately silent: this *is* the saved state, so announcing it would
    /// only cause a write of what was just read.
    func load(_ clips: [Clip]) {
        self.clips = clips
        trim()
    }

    /// Removal is from the bottom, which is what a caller about to use a
    /// clip relies on: `ClipChoice.choose` promotes it first so that the cap
    /// cannot reach it while the paste is in flight.
    private func trim() {
        guard clips.count > rememberCount else { return }
        clips.removeLast(clips.count - rememberCount)
    }
}
