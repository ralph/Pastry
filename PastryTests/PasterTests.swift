import Foundation
import Testing
@testable import Pastry

@Suite("Paster")
@MainActor
struct PasterTests {
    /// Records what the paster did to the system, in order.
    @MainActor
    final class Recorder {
        var steps: [String] = []
        var written: [String] = []
        var trustRequests = 0
        /// What `makePaster`'s write closure should run while it is inside
        /// the write; see that helper.
        var duringWrite: (@MainActor () async -> Void)?
    }

    /// `duringWrite` runs inside the write, which suspends now that it reads
    /// the pasteboard first — the same idiom as `FakeClipboard.duringRead`,
    /// and consumed on its first use for the same reason: a second write
    /// must not run it again.
    private func makePaster(
        isTrusted: @escaping () -> Bool,
        recorder: Recorder,
        keystrokeSucceeds: Bool = true,
        delay: Duration = .zero,
        duringWrite: (@MainActor () async -> Void)? = nil
    ) -> Paster {
        recorder.duringWrite = duringWrite
        return Paster(
            write: { text in
                recorder.steps.append("write")
                recorder.written.append(text)
                guard let hook = recorder.duringWrite else { return }
                recorder.duringWrite = nil
                await hook()
            },
            yieldFocus: { recorder.steps.append("yieldFocus") },
            sendPaste: {
                recorder.steps.append("sendPaste")
                return keystrokeSucceeds
            },
            isTrusted: isTrusted,
            requestTrust: { recorder.trustRequests += 1 },
            delay: delay
        )
    }

    @Test("writes, yields focus, then sends the keystroke, in that order")
    func pastesInOrder() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { true }, recorder: recorder)

        let outcome = await paster.paste("hello")

        #expect(outcome == .pasted)
        #expect(recorder.steps == ["write", "yieldFocus", "sendPaste"])
        #expect(recorder.written == ["hello"])
    }

    /// `copy(_:)` is the first half of a paste and nothing more. Merging
    /// makes something to paste; yielding focus and typing it into whatever
    /// window happens to be key is a different request.
    @Test("copying writes the text and stops there")
    func copyWritesWithoutPasting() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { true }, recorder: recorder)

        await paster.copy("joined clippings")

        #expect(recorder.steps == ["write"])
        #expect(recorder.written == ["joined clippings"])
        #expect(recorder.trustRequests == 0)
    }

    @Test("does not ask for permission it already has")
    func doesNotPromptWhenTrusted() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { true }, recorder: recorder)
        await paster.paste("hello")
        #expect(recorder.trustRequests == 0)
    }

    /// The useful half still works: the clip is on the pasteboard, so ⌘V by
    /// hand pastes it. Doing nothing at all would be worse.
    @Test("still copies the clip when permission is missing")
    func copiesWithoutPermission() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { false }, recorder: recorder)

        let outcome = await paster.paste("hello")

        #expect(outcome == .copiedWithoutPermission)
        #expect(recorder.written == ["hello"])
    }

    @Test("sends no keystroke without permission")
    func sendsNoKeystrokeWithoutPermission() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { false }, recorder: recorder)
        await paster.paste("hello")
        #expect(!recorder.steps.contains("sendPaste"))
        #expect(!recorder.steps.contains("yieldFocus"))
    }

    @Test("asks for permission when it is missing")
    func asksForPermission() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { false }, recorder: recorder)
        await paster.paste("hello")
        #expect(recorder.trustRequests == 1)
    }

    /// The system dialog is disruptive; one refusal should not mean one dialog
    /// per clip for the rest of the session.
    @Test("asks for permission only once per launch")
    func asksOnlyOnce() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { false }, recorder: recorder)
        await paster.paste("one")
        await paster.paste("two")
        await paster.paste("three")
        #expect(recorder.trustRequests == 1)
    }

    /// A failed keystroke must not be reported as a paste: the user would see
    /// nothing happen and the log would claim success.
    @Test("reports a keystroke the event stream refused")
    func reportsAFailedKeystroke() async {
        let recorder = Recorder()
        let paster = makePaster(isTrusted: { true }, recorder: recorder, keystrokeSucceeds: false)
        #expect(await paster.paste("hello") == .keystrokeFailed)
    }

    /// Two pastes across the wait would interleave — the first would resume
    /// after the second replaced the pasteboard and type the second's clip.
    @Test("refuses a second paste while one is in flight")
    func refusesOverlappingPaste() async {
        let recorder = Recorder()
        let paster = makePaster(
            isTrusted: { true },
            recorder: recorder,
            delay: .milliseconds(50)
        )

        async let first = paster.paste("A")

        // Task.yield() alone does not guarantee the first paste has started,
        // which would make this test fail against correct code. Wait for the
        // first paste to announce that it holds the guard, bounded so a
        // regression fails rather than hangs.
        var spins = 0
        while !recorder.steps.contains("yieldFocus"), spins < 10_000 {
            await Task.yield()
            spins += 1
        }
        #expect(recorder.steps.contains("yieldFocus"), "the first paste never reached its wait")

        let second = await paster.paste("B")
        let firstOutcome = await first

        #expect(firstOutcome == .pasted)
        #expect(second == .pasteboardBusy)
        // B never even reached the pasteboard.
        #expect(recorder.written == ["A"])
    }

    /// Permission can be granted in System Settings while Pastry runs, and it
    /// must start working without a relaunch.
    @Test("pastes once permission is granted mid-session")
    func noticesPermissionGrantedLater() async {
        let recorder = Recorder()
        nonisolated(unsafe) var trusted = false
        let paster = makePaster(isTrusted: { trusted }, recorder: recorder)

        #expect(await paster.paste("before") == .copiedWithoutPermission)
        trusted = true
        #expect(await paster.paste("after") == .pasted)
        #expect(recorder.steps.contains("sendPaste"))
    }

    /// Writing suspends now: it reads the pasteboard before replacing it, so
    /// a clipping nothing has captured yet is kept. That leaves a suspension
    /// point before the paste has announced itself, and a second paste
    /// arriving inside it must still be refused.
    ///
    /// The second paste is made from inside the first one's write, which is
    /// what "inside the window" means here and needs no timing to arrange.
    @Test("refuses a second paste that arrives while the first is writing")
    func refusesAPasteDuringTheWrite() async {
        let recorder = Recorder()
        var second: PasteOutcome?
        // Assigned after the paster exists, because its write closure is what
        // reaches back for it.
        var paster: Paster?
        paster = makePaster(
            isTrusted: { true },
            recorder: recorder,
            duringWrite: { second = await paster?.paste("B") }
        )

        let first = await paster?.paste("A")

        #expect(first == .pasted)
        #expect(second == .pasteboardBusy)
        // B never even reached the pasteboard.
        #expect(recorder.written == ["A"])
    }

    /// A pasted clip sits on the pasteboard written but not yet typed, so
    /// nothing else may put anything there — Merge All included, which is
    /// the one other writer. Otherwise the keystroke types the merged text
    /// into whatever the user was writing.
    @Test("refuses a copy while a paste holds the pasteboard")
    func refusesACopyDuringAPaste() async {
        let recorder = Recorder()
        var copied: Bool?
        var paster: Paster?
        paster = makePaster(
            isTrusted: { true },
            recorder: recorder,
            duringWrite: { copied = await paster?.copy("joined clippings") }
        )

        #expect(await paster?.paste("A") == .pasted)
        #expect(copied == false)
        // The merged text never reached the pasteboard.
        #expect(recorder.written == ["A"])
    }

    /// The same hazard from the other side: a copy suspends in its write
    /// too, and a paste starting inside that window would have its clip
    /// replaced by the copy's text before the keystroke landed.
    @Test("refuses a paste while a copy holds the pasteboard")
    func refusesAPasteDuringACopy() async {
        let recorder = Recorder()
        var pasted: PasteOutcome?
        var paster: Paster?
        paster = makePaster(
            isTrusted: { true },
            recorder: recorder,
            duringWrite: { pasted = await paster?.paste("A") }
        )

        #expect(await paster?.copy("joined clippings") == true)
        #expect(pasted == .pasteboardBusy)
        #expect(recorder.written == ["joined clippings"])
    }
}
