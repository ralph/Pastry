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
    /// answer is needed before the paste. It is the same guard `paste(_:)`
    /// checks, on the same actor, and `paste(_:)` claims it before its first
    /// suspension — so a second choice arriving while this one is in flight
    /// sees it set, and this one cannot be refused after promoting.
    ///
    /// - Returns: the outcome, or nil when a paste was already in flight and
    ///   this choice did nothing at all.
    @MainActor
    static func choose(
        _ clip: Clip,
        in store: ClipStore,
        with paster: Paster
    ) async -> PasteOutcome? {
        guard !paster.isPasting else { return nil }
        store.moveToTop(clip)
        return await paster.paste(clip.text)
    }
}
