import Testing
@testable import Pastry

@Suite("ClipChoice")
@MainActor
struct ClipChoiceTests {
    /// Both halves of the promotion, in one history.
    ///
    /// Promoting only afterwards loses the clip: with the history full, the
    /// capture trims the oldest row, which is the one being pasted, and there
    /// is then nothing left to promote. Promoting only beforehand keeps it
    /// but leaves the capture above it, and the pasted clip is meant to end
    /// up on top.
    ///
    /// The capture is driven from inside the write because that is where the
    /// real one happens: `ClipboardMonitor.write(_:)` polls the pasteboard
    /// before replacing it.
    @Test("keeps the chosen clip, and keeps it on top, when a capture lands mid-paste")
    func promotesAroundThePaste() async {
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
        #expect(store.clips.map(\.text) == ["the one being chosen", "copied a moment ago"])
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

    /// The target has to survive the trip. Dropping it here leaves the check
    /// in `Paster` perfectly good and perfectly unreachable, which is what
    /// the suite allowed until this test: the production wiring is the one
    /// part of this feature `AppDelegateTests` cannot reach.
    @Test("hands the paste's target on to the paster")
    func passesTheTargetOn() async {
        let store = ClipStore()
        store.add(Clip.fixture("chosen"))
        let recorder = Paster.Recorder()
        // In front is something other than the target the choice was made for.
        let paster = Paster.fixture(recorder: recorder, frontmostAppPID: { 4242 })

        let outcome = await ClipChoice.choose(
            Clip.fixture("chosen"), in: store, with: paster, into: 1111
        )

        #expect(outcome == .focusMoved)
        // Withheld, not dropped: the clip reached the pasteboard, so ⌘V by
        // hand still pastes what the user chose.
        #expect(recorder.written == ["chosen"])
        #expect(!recorder.steps.contains("sendPaste"))
    }
}
