import Foundation
import Testing
@testable import Pastry

@Suite("Paster")
@MainActor
struct PasterTests {
    @Test("writes, yields focus, then sends the keystroke, in that order")
    func pastesInOrder() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { true }, recorder: recorder)

        let outcome = await paster.paste("hello")

        #expect(outcome == .pasted)
        #expect(recorder.steps == ["write", "yieldFocus", "sendPaste"])
        #expect(recorder.written == ["hello"])
    }

    /// The setting the bezel's own behaviour hangs on: off, a chosen clipping
    /// goes to the clipboard and stops there.
    @Test("copies without typing when immediate pasting is off")
    func copiesOnlyWhenAsked() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(pastesImmediately: { false }, recorder: recorder)

        #expect(await paster.paste("hello") == .copiedOnly)
        // The whole point: the clipping is on the pasteboard.
        #expect(recorder.written == ["hello"])
        #expect(!recorder.steps.contains("sendPaste"))
    }

    /// "Put on Clipboard" in the window: a copy, whatever the setting says.
    @Test("copies without typing when that is all that was asked for")
    func copiesOnlyWithoutTyping() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { false }, recorder: recorder)

        #expect(await paster.paste("hello", typing: false) == .copiedOnly)
        #expect(recorder.steps == ["write"])
        #expect(recorder.trustRequests == 0)
    }

    // MARK: - With Pastry's window open

    private nonisolated static let ours = ProcessInfo.processInfo.processIdentifier

    @Test("types nothing when Pastry itself was in front", arguments: [ours, nil])
    func copiesOnlyForPastryItself(target: pid_t?) async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { false }, recorder: recorder, isWindowOpen: { true })
        #expect(await paster.paste("hello", into: target) == .copiedOnly)
        #expect(recorder.steps == ["write"])
        #expect(recorder.trustRequests == 0)
    }

    @Test("pastes into the other application once that is in front")
    func waitsForTheOtherApplication() async {
        let recorder = Paster.Recorder()
        var inFront = [42, Self.ours, Self.ours]
        let paster = Paster.fixture(
            recorder: recorder,
            frontmostAppPID: { inFront.isEmpty ? 42 : inFront.removeFirst() },
            isWindowOpen: { true }
        )
        #expect(await paster.paste("hello", into: 42) == .pasted)
        #expect(recorder.focusTargets == [42])
        #expect(inFront.isEmpty)
    }

    /// ⌘V would end up in the clipping being edited.
    @Test("types nothing if Pastry stays in front")
    func doesNotTypeIntoItsOwnWindow() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(
            recorder: recorder, frontmostAppPID: { Self.ours }, isWindowOpen: { true }
        )
        #expect(await paster.paste("hello", into: 42) == .focusMoved)
        #expect(!recorder.steps.contains("sendPaste"))
    }

    @Test("hands focus to the application the clip is meant for")
    func yieldsFocusToTheTarget() async {
        let recorder = Paster.Recorder()
        await Paster.fixture(recorder: recorder).paste("hello", into: 42)
        #expect(recorder.focusTargets == [42])
    }

    /// Off, nothing is going to be typed — so Pastry has no business hiding
    /// itself, waiting out the focus settle, or asking for a permission it
    /// is not about to use.
    @Test("asks for nothing it does not need when immediate pasting is off")
    func copiesOnlyWithoutSideEffects() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(
            isTrusted: { false },
            pastesImmediately: { false },
            recorder: recorder
        )

        #expect(await paster.paste("hello") == .copiedOnly)
        #expect(recorder.trustRequests == 0)
        #expect(!recorder.steps.contains("yieldFocus"))
        #expect(recorder.steps == ["write"])
    }

    /// Read per paste, not captured at construction, so the setting applies to
    /// the next clipping rather than the next launch.
    @Test("follows the setting as it changes")
    func followsTheSetting() async {
        let recorder = Paster.Recorder()
        nonisolated(unsafe) var immediately = true
        let paster = Paster.fixture(pastesImmediately: { immediately }, recorder: recorder)

        #expect(await paster.paste("first") == .pasted)
        immediately = false
        #expect(await paster.paste("second") == .copiedOnly)
        immediately = true
        #expect(await paster.paste("third") == .pasted)
    }

    @Test("does not ask for permission it already has")
    func doesNotPromptWhenTrusted() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { true }, recorder: recorder)
        await paster.paste("hello")
        #expect(recorder.trustRequests == 0)
    }

    /// The useful half still works: the clip is on the pasteboard, so ⌘V by
    /// hand pastes it. Doing nothing at all would be worse.
    @Test("still copies the clip when permission is missing")
    func copiesWithoutPermission() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { false }, recorder: recorder)

        let outcome = await paster.paste("hello")

        #expect(outcome == .copiedWithoutPermission)
        #expect(recorder.written == ["hello"])
    }

    @Test("sends no keystroke without permission")
    func sendsNoKeystrokeWithoutPermission() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { false }, recorder: recorder)
        await paster.paste("hello")
        #expect(!recorder.steps.contains("sendPaste"))
        #expect(!recorder.steps.contains("yieldFocus"))
    }

    @Test("asks for permission when it is missing")
    func asksForPermission() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { false }, recorder: recorder)
        await paster.paste("hello")
        #expect(recorder.trustRequests == 1)
    }

    /// The system dialog is disruptive; one refusal should not mean one dialog
    /// per clip for the rest of the session.
    @Test("asks for permission only once per launch")
    func asksOnlyOnce() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { false }, recorder: recorder)
        await paster.paste("one")
        await paster.paste("two")
        await paster.paste("three")
        #expect(recorder.trustRequests == 1)
    }

    /// A failed keystroke must not be reported as a paste: the user would see
    /// nothing happen and the log would claim success.
    @Test("reports a keystroke the event stream refused")
    func reportsAFailedKeystroke() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(isTrusted: { true }, recorder: recorder, keystrokeSucceeds: false)
        #expect(await paster.paste("hello") == .keystrokeFailed)
    }

    /// Two pastes across the wait would interleave — the first would resume
    /// after the second replaced the pasteboard and type the second's clip.
    @Test("refuses a second paste while one is in flight")
    func refusesOverlappingPaste() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(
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
        #expect(second == .alreadyPasting)
        // B never even reached the pasteboard.
        #expect(recorder.written == ["A"])
    }

    /// Permission can be granted in System Settings while Pastry runs, and it
    /// must start working without a relaunch.
    @Test("pastes once permission is granted mid-session")
    func noticesPermissionGrantedLater() async {
        let recorder = Paster.Recorder()
        nonisolated(unsafe) var trusted = false
        let paster = Paster.fixture(isTrusted: { trusted }, recorder: recorder)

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
        let recorder = Paster.Recorder()
        var second: PasteOutcome?
        // Assigned after the paster exists, because its write closure is what
        // reaches back for it.
        var paster: Paster?
        paster = Paster.fixture(
            isTrusted: { true },
            recorder: recorder,
            duringWrite: { second = await paster?.paste("B") }
        )

        let first = await paster?.paste("A")

        #expect(first == .pasted)
        #expect(second == .alreadyPasting)
        // B never even reached the pasteboard.
        #expect(recorder.written == ["A"])
    }

    /// Putting the clip on the pasteboard can take seconds, and a user who
    /// gives up waiting and switches applications would otherwise have it
    /// typed into whatever they switched to. The clip is on the pasteboard
    /// either way, so this costs them a ⌘V rather than text in the wrong
    /// document.
    ///
    /// Processes rather than bundles throughout: two copies of one
    /// application share a name and a bundle URL, and moving between them is
    /// still moving.
    @Test("withholds the keystroke when a third process came forward")
    func withholdsTheKeystrokeWhenFocusMoved() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(recorder: recorder, frontmostAppPID: { 4242 })

        #expect(await paster.paste("hello", into: 1111) == .focusMoved)
        #expect(!recorder.steps.contains("sendPaste"))
        // Nor was focus yielded and the settle waited out for a keystroke
        // that was never going to be sent: the question is asked as soon as
        // the write is done.
        #expect(!recorder.steps.contains("yieldFocus"))
        // The clip still reached the pasteboard, so ⌘V by hand works.
        #expect(recorder.written == ["hello"])
    }

    @Test("sends the keystroke when the target is still in front")
    func sendsTheKeystrokeToTheTarget() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(recorder: recorder, frontmostAppPID: { 1111 })

        #expect(await paster.paste("hello", into: 1111) == .pasted)
    }

    /// The one that keeps this from breaking every ordinary paste.
    /// `NSWorkspace.frontmostApplication` lags an activation — the comment on
    /// `AppDelegate.menuWillOpen` records measuring exactly that — so seeing
    /// Pastry in front means the handoff has not landed yet, not that the
    /// user went anywhere.
    @Test("sends the keystroke while Pastry itself is still reported in front")
    func sendsTheKeystrokeWhenPastryIsInFront() async {
        let recorder = Paster.Recorder()
        let ours = ProcessInfo.processInfo.processIdentifier
        let paster = Paster.fixture(recorder: recorder, frontmostAppPID: { ours })

        #expect(await paster.paste("hello", into: 1111) == .pasted)
    }

    /// A clip chosen while Pastry's own Settings window was in front has no
    /// other application to compare against, and hiding Pastry hands focus to
    /// whatever was behind it. Withholding on that would be withholding on
    /// the user doing nothing wrong.
    @Test("sends the keystroke when Pastry itself was the target")
    func sendsTheKeystrokeWhenPastryWasTheTarget() async {
        let recorder = Paster.Recorder()
        let ours = ProcessInfo.processInfo.processIdentifier
        let paster = Paster.fixture(recorder: recorder, frontmostAppPID: { 4242 })

        #expect(await paster.paste("hello", into: ours) == .pasted)
    }

    /// Nothing to compare against is not a reason to withhold anything.
    @Test("checks nothing when no target was given")
    func checksNothingWithoutATarget() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(recorder: recorder, frontmostAppPID: { 4242 })

        #expect(await paster.paste("hello") == .pasted)
    }

    /// Nothing in front is not somebody else. Every other test in this file
    /// takes the fixture's default of no frontmost process, but always with
    /// no target either, where the check stops before it looks — so this is
    /// the only one that reaches the combination.
    @Test("sends the keystroke when nothing at all is in front")
    func sendsTheKeystrokeWhenNothingIsInFront() async {
        let recorder = Paster.Recorder()
        let paster = Paster.fixture(recorder: recorder, frontmostAppPID: { nil })

        #expect(await paster.paste("hello", into: 1111) == .pasted)
    }
}
