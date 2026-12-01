import AppKit
import Testing
@testable import Pastry

@Suite("KeyRecorderView")
@MainActor
struct KeyRecorderViewTests {
    /// A window the recorder can be first responder in. Off screen on purpose:
    /// first responder and the view/window callbacks do not need a visible
    /// window, and a visible one would steal focus from whatever is running
    /// the tests.
    private func makeWindow() -> NSWindow {
        NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
    }

    private func makeRecorder(in window: NSWindow) -> KeyRecorderView {
        let recorder = KeyRecorderView()
        recorder.combinationTitle = "⇧⌘V"
        window.contentView?.addSubview(recorder)
        return recorder
    }

    @Test("shows the combination until it is asked to listen")
    func idleTitle() {
        let window = makeWindow()
        let recorder = makeRecorder(in: window)

        #expect(recorder.title == "⇧⌘V")
        #expect(recorder.state == .off)
    }

    @Test("says it is listening once it is first responder")
    func recordingTitle() {
        let window = makeWindow()
        let recorder = makeRecorder(in: window)

        window.makeFirstResponder(recorder)

        #expect(recorder.title == Strings.settingsHotKeysRecording.text)
        #expect(recorder.state == .on)
    }

    /// The regression this suite exists for.
    ///
    /// Leaving the Hotkeys tab takes the recorder out of the window, which
    /// stops the event monitor. AppKit does not call `resignFirstResponder`
    /// on a view pulled out of its window, so nothing else puts the button
    /// back: it kept saying "press a combination" while listening to nothing.
    @Test("stops saying it is listening when it leaves the window")
    func leavingTheWindow() {
        let window = makeWindow()
        let recorder = makeRecorder(in: window)
        window.makeFirstResponder(recorder)

        recorder.removeFromSuperview()

        #expect(recorder.title == "⇧⌘V")
        #expect(recorder.state == .off)
    }

    /// Coming back is the half the user sees: SwiftUI hands the same view
    /// back when the tab returns, so a stale `isRecording` would still be
    /// there to show.
    @Test("comes back idle when the tab returns")
    func returningToTheWindow() {
        let window = makeWindow()
        let recorder = makeRecorder(in: window)
        window.makeFirstResponder(recorder)
        recorder.removeFromSuperview()

        window.contentView?.addSubview(recorder)

        #expect(recorder.title == "⇧⌘V")
        #expect(recorder.state == .off)
    }

    /// Losing focus to another control is the path AppKit does handle, and
    /// it has to keep working: the fix must not rely on the view leaving.
    @Test("stops saying it is listening when focus moves away")
    func losingFirstResponder() {
        let window = makeWindow()
        let recorder = makeRecorder(in: window)
        window.makeFirstResponder(recorder)

        window.makeFirstResponder(nil)

        #expect(recorder.title == "⇧⌘V")
        #expect(recorder.state == .off)
    }
}
