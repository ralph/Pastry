import Foundation

/// What choosing a clip does — from the menu, or from the bezel.
///
/// Its own place because the order is the whole content of it, and the order
/// is not obvious. It would otherwise sit in `AppDelegate`, which installs
/// nothing under a test run and so cannot be driven by one; here the two
/// collaborators are parameters, which is what makes the order checkable.
enum ClipChoice {
    /// Promotes the clip, then pastes it.
    ///
    /// Promoting comes first. Pasting captures whatever is on the pasteboard
    /// before replacing it — `ClipboardMonitor.write(_:)` polls, so that a
    /// clipping copied a moment ago is not destroyed — and a capture into a
    /// full history trims the oldest row. If the user chose the oldest row,
    /// that is this clip: it would be pasted and then dropped from the
    /// history, with the promotion afterwards finding nothing to promote.
    /// Promoting first puts it out of the trim's reach. It also means the
    /// history reflects the choice at once, rather than after a read that
    /// can take seconds.
    ///
    /// Nothing is promoted for a paste that will be refused outright: it is
    /// dropped without reaching the pasteboard, and moving the clip for it
    /// would rearrange the history visibly with no pasted text to show for
    /// it. `isPasting` is read rather than taken from the outcome because the
    /// answer is needed before the promotion, which an outcome cannot give.
    /// Why reading it early is sound — the flag is claimed before the first
    /// suspension — is in `Paster.paste(_:)`, which also makes the refusal
    /// here and the one there the same answer.
    ///
    /// One window stays open, and is not worth what closing it would cost.
    /// `AppDelegate` reaches this through a `Task`, so a capture resuming in
    /// the hop before that task runs can still trim the clip. Promoting
    /// before the task is enqueued would close it, and would put the order
    /// back in `AppDelegate`, where no test can reach it — trading a proven
    /// invariant for a narrower unproven one. What the fix set out to remove
    /// was a window as long as a pasteboard read; what is left is one turn of
    /// the main actor.
    ///
    /// - Returns: `.alreadyPasting` when a paste was already in flight and
    ///   this choice did nothing at all; otherwise the paste's own outcome.
    @MainActor
    @discardableResult
    static func choose(
        _ clip: Clip,
        in store: ClipStore,
        with paster: Paster
    ) async -> PasteOutcome {
        guard !paster.isPasting else { return .alreadyPasting }
        store.moveToTop(clip)
        return await paster.paste(clip.text)
    }
}
