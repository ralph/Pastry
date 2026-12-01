import AppKit
import SwiftUI

/// The control that listens for a combination.
///
/// An `NSButton` subclass rather than a hand-drawn view: it brings the focus
/// ring, the pressed state, the contrast and transparency settings, and — the
/// part a custom view silently loses — a role and a title for VoiceOver.
///
/// What it does add is seeing keys before anything else interprets them.
/// `keyDown(with:)` is taken while recording, and so is
/// `performKeyEquivalent(with:)`: without the latter, recording ⌘Q would quit
/// Pastry and ⌘W would close the window instead of either being recorded.
final class KeyRecorderView: NSButton {
    var onOutcome: ((HotKeyRecordingOutcome) -> Void)?

    private var monitor: Any?
    private var closing: NSObjectProtocol?

    /// What to show when not recording.
    var combinationTitle = "" {
        didSet {
            guard combinationTitle != oldValue else { return }
            refreshTitle()
        }
    }

    private var isRecording = false {
        didSet {
            guard isRecording != oldValue else { return }
            state = isRecording ? .on : .off
            refreshTitle()
        }
    }

    // NSControl only takes first responder when full keyboard access is on,
    // and this control is useless if it cannot.
    override var acceptsFirstResponder: Bool { true }

    init() {
        super.init(frame: .zero)
        bezelStyle = .rounded
        setButtonType(.pushOnPushOff)
        target = self
        action = #selector(startRecording)
        refreshTitle()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func startRecording() {
        window?.makeFirstResponder(self)
        // The button toggles its own state on every click. A second click
        // while already recording would turn it visually off while the
        // recorder went on listening, so the state is put back to whatever
        // is actually happening.
        state = isRecording ? .on : .off
    }

    override func becomeFirstResponder() -> Bool {
        isRecording = true
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        return super.resignFirstResponder()
    }

    /// Resigns on the way out, while that is still possible.
    ///
    /// AppKit drops a departing view as first responder without telling it:
    /// `resignFirstResponder()` is not called on a view pulled out of its
    /// window, so a recording left running by switching to the other
    /// settings tab had nothing to end it, and the button came back lit and
    /// still reading "press a combination". Here the view still has its
    /// window and is still that window's first responder, so the resignation
    /// AppKit omits can simply be made to happen — which keeps "recording
    /// ends" in `resignFirstResponder()`, the one place that owns it.
    /// Leaving is the whole of it: a view moved straight from one window to
    /// another never passes through "no window", so anything keyed to
    /// arriving nowhere would keep watching the window it left.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        guard newWindow !== window else { return }
        // Only this view's own turn as first responder is given up: anything
        // else the window has focused is none of the recorder's business.
        if window?.firstResponder === self { window?.makeFirstResponder(nil) }
        stopWatching()
    }

    /// Watches keys for as long as the recorder has a window.
    ///
    /// A local monitor rather than `keyDown`, because by the time an event
    /// reaches a view AppKit has already acted on some of them: Tab moves
    /// focus, Space and Return work the button, and ⌘-anything is a key
    /// equivalent that the window or NSApp claims first. The monitor sees
    /// every one before any of that and can swallow it.
    ///
    /// Local, not global: this window belongs to the active application.
    /// Kept for the view's lifetime and gated on `isRecording`, rather than
    /// torn down from inside its own handler.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // Arriving is the whole of this one: `viewWillMove(toWindow:)` has
        // already let go of whatever window the recorder came from.
        guard let host = window, monitor == nil else { return }
        // A closing window keeps its views and its first responder, so none
        // of the callbacks above fire and the recording would go on: a
        // recording abandoned by closing the settings window went on
        // listening through a monitor that is still installed, and took the
        // next key pressed anywhere in Pastry — the bezel's own j or k — as
        // the new hotkey, silently. Closing is leaving too.
        closing = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: host,
            // No queue, so this runs where the notification is posted — the
            // main thread, inside `close()`, while the window still has a
            // first responder to give up. An `OperationQueue.main` observer
            // would be a turn of the run loop too late.
            queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                // Reached through `self`, not by capturing the window: the
                // notification centre holds this block, so a captured window
                // would be held by it too — and the window owns the view
                // that owns the registration.
                guard let self, let window = self.window,
                      window.firstResponder === self
                else { return }
                window.makeFirstResponder(nil)
            }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, isRecording else { return event }
            let outcome = HotKeyRecording.outcome(
                keyCode: event.keyCode,
                modifiers: event.modifierFlags
            )
            // Every outcome is conclusive: a modifier pressed on its own
            // arrives through flagsChanged, which this never matches.
            window?.makeFirstResponder(nil)
            onOutcome?(outcome)
            return nil
        }
    }

    /// Lets go of the window the recorder is leaving: both the key monitor
    /// and the watch on that window closing.
    private func stopWatching() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let closing { NotificationCenter.default.removeObserver(closing) }
        closing = nil
    }

    private func refreshTitle() {
        title = isRecording ? Strings.settingsHotKeysRecording.text : combinationTitle
    }
}

/// `KeyRecorderView` for SwiftUI.
struct KeyRecorder: NSViewRepresentable {
    let title: String
    let onOutcome: (HotKeyRecordingOutcome) -> Void

    func makeNSView(context: Context) -> KeyRecorderView {
        let view = KeyRecorderView()
        view.combinationTitle = title
        view.onOutcome = onOutcome
        return view
    }

    func updateNSView(_ view: KeyRecorderView, context: Context) {
        view.combinationTitle = title
        view.onOutcome = onOutcome
    }
}
