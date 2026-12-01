import AppKit

enum PasteOutcome: String, Equatable {
    case pasted
    /// The clip is on the pasteboard, but Pastry may not synthesise keystrokes.
    case copiedWithoutPermission
    /// Permission was granted, but the event stream refused the keystroke.
    case keystrokeFailed
    /// Abandoned before the keystroke, so nothing was typed anywhere.
    case cancelled
    /// Something else held the pasteboard — another paste, or a merge
    /// putting its joined text there. This one did nothing at all.
    case pasteboardBusy
}

/// Puts a clip where the user is typing.
///
/// Every system effect is injected, so the order of the steps and the
/// permission branch are testable without touching the real pasteboard,
/// focus or event stream.
@MainActor
final class Paster {
    private let write: (String) async -> Void
    private let yieldFocus: () -> Void
    private let sendPaste: () -> Bool
    private let isTrusted: () -> Bool
    private let requestTrust: () -> Void
    private let delay: Duration
    private var hasAskedForPermission = false
    /// True from the moment anything here starts putting text on the
    /// pasteboard until it has finished with it — a paste through its
    /// keystroke, a copy through its write.
    ///
    /// Two things rest on it. Nothing else may write to the pasteboard in
    /// the meantime: a paste leaves its clip sitting there written but not
    /// yet typed, and whatever lands in between is what gets typed instead.
    /// And nothing may take key status, which is why this is readable — the
    /// keystroke is synthesised into whatever window is key.
    private(set) var isHoldingThePasteboard = false

    init(
        write: @escaping (String) async -> Void,
        yieldFocus: @escaping () -> Void = { NSApp.hide(nil) },
        sendPaste: @escaping () -> Bool = { Keystroke.commandV() },
        isTrusted: @escaping () -> Bool = { Accessibility.isTrusted },
        requestTrust: @escaping () -> Void = { Accessibility.requestTrust() },
        delay: Duration = .milliseconds(200)
    ) {
        self.write = write
        self.yieldFocus = yieldFocus
        self.sendPaste = sendPaste
        self.isTrusted = isTrusted
        self.requestTrust = requestTrust
        self.delay = delay
    }

    /// Puts text on the pasteboard without pasting it.
    ///
    /// The first half of `paste(_:)`, for the callers that want the text
    /// available rather than typed somewhere — merging makes something to
    /// paste, it does not paste it. Through the same `write`, so it reaches
    /// the pasteboard the one way this app writes to it.
    ///
    /// Refused while a paste holds the pasteboard, for the reason a second
    /// paste is: that clip is written and waiting for its keystroke, so
    /// replacing it would mean this text got typed into the user's document
    /// instead. The caller keeps whatever it was going to write; for a
    /// merge, the joined clipping is in the history and still reachable
    /// from the menu.
    ///
    /// - Returns: whether the text reached the pasteboard.
    @discardableResult
    func copy(_ text: String) async -> Bool {
        guard !isHoldingThePasteboard else { return false }
        isHoldingThePasteboard = true
        defer { isHoldingThePasteboard = false }

        await write(text)
        return true
    }

    @discardableResult
    func paste(_ text: String) async -> PasteOutcome {
        // Two pastes in flight would interleave across the wait: the first
        // would resume after the second had already replaced the pasteboard,
        // and post the second's clip. Reachable once a hotkey can start one.
        guard !isHoldingThePasteboard else { return .pasteboardBusy }

        // Claimed before the write rather than after it: the write suspends
        // to read the pasteboard first, so anything arriving in that window
        // would otherwise pass the guard above.
        isHoldingThePasteboard = true
        defer { isHoldingThePasteboard = false }

        // The clip goes on the pasteboard either way: without permission the
        // user can still paste it by hand, which is far better than nothing.
        await write(text)

        guard isTrusted() else {
            if !hasAskedForPermission {
                hasAskedForPermission = true
                requestTrust()
            }
            return .copiedWithoutPermission
        }

        // Returns the keyboard to the application the user came from. On the
        // status-menu path there is usually nothing to give back — the menu
        // tracks without activating an LSUIElement app — but the bezel and
        // the About panel do take focus, and this is what hands it back.
        yieldFocus()

        do {
            // The window server moves focus asynchronously and reports no
            // completion, so the keystroke waits. 0.2 s is Flycut's value.
            try await Task.sleep(for: delay)
        } catch {
            // Cancelled. Falling through would fire the keystroke early, into
            // whatever happens to have focus now — the opposite of stopping.
            return .cancelled
        }

        // The sleep can finish while the main actor is busy; a cancellation
        // arriving in that gap cannot make it throw retroactively, so check
        // again rather than typing into whatever has focus now.
        if Task.isCancelled { return .cancelled }

        return sendPaste() ? .pasted : .keystrokeFailed
    }
}
