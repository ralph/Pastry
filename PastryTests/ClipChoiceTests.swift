import Testing
@testable import Pastry

@Suite("ClipChoice")
@MainActor
struct ClipChoiceTests {
    /// The reason the promotion comes first. With the history full, a capture
    /// during the paste trims the oldest row — and that is the clip being
    /// pasted, if the user chose the oldest row. Promoting afterwards would
    /// find it already gone: pasted, and then lost from the history.
    ///
    /// The capture is driven from inside the write because that is where the
    /// real one happens: `ClipboardMonitor.write(_:)` polls the pasteboard
    /// before replacing it.
    @Test("promotes the chosen clip before pasting, so a capture cannot trim it")
    func promotesBeforePasting() async {
        let store = ClipStore(rememberCount: 2)
        store.add(Clip.fixture("the one being chosen"))
        store.add(Clip.fixture("newer"))
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(recorder: recorder)
        recorder.duringWrite = { store.add(Clip.fixture("copied a moment ago")) }

        let outcome = await ClipChoice.choose(
            Clip.fixture("the one being chosen"), in: store, with: paster
        )

        #expect(outcome == .pasted)
        #expect(store.clips.map(\.text) == ["copied a moment ago", "the one being chosen"])
    }

    /// A choice made while a paste is in flight reaches the pasteboard not at
    /// all, so reordering the history for it would show a change with no
    /// pasted text behind it.
    @Test("reorders nothing, and reports nothing done, for a paste already in flight")
    func refusedChoiceChangesNothing() async {
        let store = ClipStore()
        store.add(Clip.fixture("older"))
        store.add(Clip.fixture("newer"))
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(recorder: recorder)
        var second: PasteOutcome?
        // Made from inside the first paste's own write, which is the one place
        // a paste is provably in flight.
        recorder.duringWrite = {
            second = await ClipChoice.choose(
                Clip.fixture("older"), in: store, with: paster
            )
        }

        let first = await ClipChoice.choose(Clip.fixture("newer"), in: store, with: paster)

        #expect(first == .pasted)
        #expect(second == .alreadyPasting)
        // "older" never moved, so the refused choice promoted nothing, and
        // only the first clip was written.
        #expect(store.clips.map(\.text) == ["newer", "older"])
        #expect(recorder.written == ["newer"])
    }
}
