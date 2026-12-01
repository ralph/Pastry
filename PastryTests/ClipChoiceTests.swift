import Testing
@testable import Pastry

@Suite("ClipChoice")
@MainActor
struct ClipChoiceTests {
    /// Holds what should run inside the write, so the write closure can take
    /// it and put it back as nil. `PasterTests.Recorder` carries the same
    /// hook for the same reason.
    @MainActor
    private final class Hook {
        var run: (@MainActor () async -> Void)?
    }

    /// A paster whose write stands in for the real one: writing reads the
    /// pasteboard first, so anything the hook does happens while the paste is
    /// genuinely in flight.
    ///
    /// The hook is consumed on first use. Correct code never reaches a second
    /// write here, and a regression that did would run the hook again and
    /// start another paste, hanging the run instead of failing it.
    private func makePaster(_ hook: Hook) -> Paster {
        Paster(
            write: { _ in
                guard let run = hook.run else { return }
                hook.run = nil
                await run()
            },
            yieldFocus: {},
            sendPaste: { true },
            isTrusted: { true },
            requestTrust: {},
            delay: .zero
        )
    }

    /// The reason the promotion comes first. With the history full, a capture
    /// during the paste trims the oldest row — and that is the clip being
    /// pasted, if the user chose the oldest row. Promoting afterwards would
    /// find it already gone: pasted, and then lost from the history.
    @Test("promotes the chosen clip before pasting, so a capture cannot trim it")
    func promotesBeforePasting() async {
        let store = ClipStore(rememberCount: 2)
        store.add(Clip.fixture("the one being chosen"))
        store.add(Clip.fixture("newer"))
        let hook = Hook()
        hook.run = { store.add(Clip.fixture("copied a moment ago")) }

        let outcome = await ClipChoice.choose(
            Clip.fixture("the one being chosen"), in: store, with: makePaster(hook)
        )

        #expect(outcome == .pasted)
        #expect(store.clips.map(\.text) == ["copied a moment ago", "the one being chosen"])
    }

    @Test("puts the chosen clip on top")
    func promotesTheClip() async {
        let store = ClipStore()
        store.add(Clip.fixture("older"))
        store.add(Clip.fixture("newer"))

        await ClipChoice.choose(Clip.fixture("older"), in: store, with: makePaster(Hook()))

        #expect(store.clips.map(\.text) == ["older", "newer"])
    }

    /// A choice made while a paste is in flight reaches the pasteboard not at
    /// all, so reordering the history for it would show a change with no
    /// pasted text behind it.
    @Test("reorders nothing, and reports nothing, for a paste already in flight")
    func refusedChoiceChangesNothing() async {
        let store = ClipStore()
        store.add(Clip.fixture("older"))
        store.add(Clip.fixture("newer"))
        let hook = Hook()
        var paster: Paster?
        var secondWasRefused: Bool?
        // Made from inside the first paste's own write, which is the one place
        // a paste is provably in flight.
        hook.run = {
            guard let paster else { return }
            secondWasRefused = await ClipChoice.choose(
                Clip.fixture("older"), in: store, with: paster
            ) == nil
        }
        paster = makePaster(hook)

        let first = await ClipChoice.choose(Clip.fixture("newer"), in: store, with: paster!)

        #expect(first == .pasted)
        #expect(secondWasRefused == true)
        // "older" never moved, so the refused choice promoted nothing.
        #expect(store.clips.map(\.text) == ["newer", "older"])
    }
}
