import Foundation

/// What choosing a clip does — from the menu, or from the bezel.
///
/// Its own place because the order is the whole content of it, and the order
/// is not obvious. It would otherwise sit in `AppDelegate`, which installs
/// nothing under a test run and so cannot be driven by one; here the two
/// collaborators are parameters, which is what makes the order checkable.
enum ClipChoice {
    /// Promotes the clip, pastes it, and promotes it again.
    ///
    /// Twice, because the paste captures. `ClipboardMonitor.write(_:)` polls
    /// the pasteboard before replacing it, so that a clipping copied a moment
    /// ago is not destroyed, and that capture lands in the middle of this.
    ///
    /// **Before**, because a capture into a full history trims the oldest
    /// row. If the user chose the oldest row, that is this clip: it would be
    /// pasted and then dropped from the history, with a promotion afterwards
    /// finding nothing left to promote. Promoting first puts it out of the
    /// trim's reach, and means the history reflects the choice at once rather
    /// than after a read that can take seconds.
    ///
    /// **After**, because the capture goes in at the top. Promoting only
    /// beforehand would leave the clipping that arrived during the paste
    /// sitting above the one the user just pasted — and "move pasted item to
    /// top of stack" is the behaviour this app was specified to keep, so the
    /// next tap of the hotkey would offer the wrong clip. `moveToTop(_:)`
    /// returns without announcing anything when the clip is already first,
    /// which is every paste that captured nothing.
    ///
    /// Nothing is promoted for a paste that will be refused outright: it is
    /// dropped without reaching the pasteboard, and moving the clip for it
    /// would rearrange the history visibly with no pasted text to show for
    /// it. That is `.alreadyPasting` only. A paste withheld because focus
    /// moved on — `.focusMoved` — did reach the pasteboard, so the clip is
    /// promoted for it, and ⌘V by hand still pastes what the user chose. `isPasting` is read rather than taken from the outcome because the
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
    static func choose(
        _ clip: Clip,
        in store: ClipStore,
        with paster: Paster,
        into target: pid_t? = nil,
        typing: Bool = true
    ) async -> PasteOutcome {
        guard !paster.isPasting else { return .alreadyPasting }
        store.moveToTop(clip)
        let outcome = await paster.paste(clip.text, into: target, typing: typing)
        store.moveToTop(clip)
        return outcome
    }
}
