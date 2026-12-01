import AppKit
import Testing
@testable import Pastry

@Suite("KeyRecorderView")
@MainActor
struct KeyRecorderViewTests {
    /// What the recorder shows when it is not listening. Any string would
    /// do — the recorder is handed a title and never reads a combination —
    /// so one copy keeps the expectations from drifting from the input.
    private let combinationTitle = "⇧⌘V"

    /// A recorder in a window it can be first responder in.
    ///
    /// Off screen and deferred on purpose: first responder and the
    /// view/window callbacks need neither a visible window nor a window
    /// device, and a visible one would steal focus from whatever is running
    /// the tests. The window comes back because a view does not retain its
    /// own, and because `NSApp` holds on to every window that is not closed.
    private func makeRecorder() -> (NSWindow, KeyRecorderView) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        // A window built this way still releases itself when closed, which
        // under ARC is one release too many and takes the test process with
        // it. The close below is only to get it out of `NSApp`'s list.
        window.isReleasedWhenClosed = false
        let recorder = KeyRecorderView()
        recorder.combinationTitle = combinationTitle
        window.contentView?.addSubview(recorder)
        return (window, recorder)
    }

    @Test("shows the combination until it is asked to listen")
    func idleTitle() {
        let (window, recorder) = makeRecorder()
        defer { window.close() }

        #expect(recorder.title == combinationTitle)
        #expect(recorder.state == .off)
    }

    @Test("says it is listening once it is first responder")
    func recordingTitle() {
        let (window, recorder) = makeRecorder()
        defer { window.close() }

        window.makeFirstResponder(recorder)

        #expect(recorder.title == Strings.settingsHotKeysRecording.text)
        #expect(recorder.state == .on)
    }

    /// The regression this suite exists for.
    ///
    /// Leaving the Hotkeys tab takes the recorder out of the window. AppKit
    /// does not call `resignFirstResponder` on a view it pulls out, so until
    /// the recorder resigned on its own way out, nothing put the button
    /// back: it kept saying "press a combination" while listening to nothing.
    @Test("stops saying it is listening when it leaves the window")
    func leavingTheWindow() {
        let (window, recorder) = makeRecorder()
        defer { window.close() }
        window.makeFirstResponder(recorder)

        recorder.removeFromSuperview()

        #expect(recorder.title == combinationTitle)
        #expect(recorder.state == .off)
    }

    /// Coming back is the half the user sees: SwiftUI hands the same view
    /// back when the tab returns, so a stale `isRecording` would still be
    /// there to show.
    @Test("comes back idle when the tab returns")
    func returningToTheWindow() {
        let (window, recorder) = makeRecorder()
        defer { window.close() }
        window.makeFirstResponder(recorder)
        recorder.removeFromSuperview()

        window.contentView?.addSubview(recorder)

        #expect(recorder.title == combinationTitle)
        #expect(recorder.state == .off)
    }

    /// Losing focus to another control is the path AppKit does report, and
    /// it has to keep working: the fix must not rely on the view leaving.
    @Test("stops saying it is listening when focus moves away")
    func losingFirstResponder() {
        let (window, recorder) = makeRecorder()
        defer { window.close() }
        window.makeFirstResponder(recorder)

        window.makeFirstResponder(nil)

        #expect(recorder.title == combinationTitle)
        #expect(recorder.state == .off)
    }

    /// Closing the settings window is leaving it too, and it is the path no
    /// view or responder callback reports: the window keeps its views and
    /// its first responder. A recording abandoned by closing the window went
    /// on listening through a monitor that was still installed, and took the
    /// next key pressed anywhere in Pastry as the new hotkey, silently.
    @Test("stops saying it is listening when the window closes")
    func closingTheWindow() {
        let (window, recorder) = makeRecorder()
        window.makeFirstResponder(recorder)

        window.close()

        #expect(recorder.title == combinationTitle)
        #expect(recorder.state == .off)
    }

    /// A recorder moved straight from one window to another never passes
    /// through "no window", so a watch keyed to arriving nowhere would stay
    /// on the window it left: closing that one would cancel a recording in
    /// the new one, and closing the new one would not.
    ///
    /// Nothing in Pastry moves a recorder between windows. The test is here
    /// because the alternative is code that is only right by coincidence.
    @Test("takes its watch with it to another window")
    func movingBetweenWindows() {
        let (first, recorder) = makeRecorder()
        // The second window's own recorder is incidental: the helper makes a
        // window with one in it, and this test needs the window.
        let (second, _) = makeRecorder()

        second.contentView?.addSubview(recorder)
        second.makeFirstResponder(recorder)
        #expect(recorder.title == Strings.settingsHotKeysRecording.text)

        first.close()
        #expect(recorder.title == Strings.settingsHotKeysRecording.text)

        second.close()
        #expect(recorder.title == combinationTitle)
        #expect(recorder.state == .off)
    }

    /// The resignation on the way out is the recorder's own, not a reset of
    /// whatever the window happens to be focusing. A recorder that never
    /// took focus has to leave the window's first responder where it is —
    /// a second recorder here, because `NSControl` takes first responder
    /// only when full keyboard access is on and `KeyRecorderView` is the
    /// control in this project that says it always will.
    @Test("leaves another control's focus alone on its way out")
    func leavingWithoutFocus() {
        let (window, leaving) = makeRecorder()
        defer { window.close() }
        let listening = KeyRecorderView()
        listening.combinationTitle = combinationTitle
        window.contentView?.addSubview(listening)
        window.makeFirstResponder(listening)

        leaving.removeFromSuperview()

        #expect(window.firstResponder === listening)
        #expect(listening.title == Strings.settingsHotKeysRecording.text)
    }
}
