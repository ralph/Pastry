import AppKit

enum PasteOutcome: String, Equatable {
    case pasted
    /// The clip is on the pasteboard, but Pastry may not synthesise keystrokes.
    case copiedWithoutPermission
    /// Permission was granted, but the event stream refused the keystroke.
    case keystrokeFailed
    /// The user asked for this: "Paste immediately" is off, or the clipping
    /// was only to be copied, so nothing was typed. Not a failure, and not
    /// silent in the way `focusMoved` is — it is the setting doing what it
    /// says.
    case copiedOnly
    /// Abandoned before the keystroke, so nothing was typed anywhere.
    case cancelled
    /// Another paste was still in flight; this one did nothing at all.
    case alreadyPasting
    /// Something other than the clip's own application was in front when the
    /// keystroke would have been sent, so it was withheld. The clip is on the
    /// pasteboard and ⌘V by hand still pastes it.
    ///
    /// Deliberately silent, which is a decision rather than an omission.
    /// There is nowhere to say it: the bezel calls `hide()` before it pastes,
    /// and the status menu has closed, so neither path has anything on screen
    /// — a message would mean new UI of its own.
    ///
    /// And the likeliest way to get here is not the user walking away. The
    /// window this guards is mostly the 0.2 s focus settle, not the catch-up
    /// read that prompted it: `catchUp()` returns at once unless a change is
    /// sitting unpolled, which it rarely is. So the common case is another
    /// application stealing the front — a call window, an installer
    /// finishing, something launched a minute ago finally appearing — which
    /// the user did not ask for and would not want explained.
    ///
    /// What there is instead is the log: `AppDelegate.choose` records this
    /// outcome by name, so a paste that did nothing can be accounted for
    /// after the fact. The same bargain the display-sleep pause takes, for
    /// the same reason — the only other sign is something not happening.
    case focusMoved
}

/// Puts a clip where the user is typing.
///
/// Every system effect is injected, so the order of the steps and the
/// permission branch are testable without touching the real pasteboard,
/// focus or event stream.
@MainActor
final class Paster {
    private let write: (String) async -> Void
    private let pastesImmediately: () -> Bool
    private let frontmostAppPID: () -> pid_t?
    private let isWindowOpen: () -> Bool
    private let hide: () -> Void
    private let activate: (pid_t) -> Void
    private let sendPaste: () -> Bool
    private let isTrusted: () -> Bool
    private let requestTrust: () -> Void
    private let delay: Duration
    private var hasAskedForPermission = false
    /// True from the moment a paste starts until its keystroke has been
    /// sent — the whole stretch in which the clip is on the pasteboard
    /// waiting to be typed. Readable because the keystroke is synthesised
    /// into whatever window is key, so anything that could take key status
    /// in the meantime has to hold off until this is false.
    private(set) var isPasting = false {
        didSet {
            guard !isPasting else { return }
            let waiters = idleWaiters
            idleWaiters = []
            for waiter in waiters { waiter.resume() }
        }
    }
    private var idleWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        write: @escaping (String) async -> Void,
        /// Read on every paste rather than captured once, so turning the
        /// setting off takes effect on the next clipping and not the next
        /// launch.
        pastesImmediately: @escaping () -> Bool = { true },
        frontmostAppPID: @escaping () -> pid_t? = {
            NSWorkspace.shared.frontmostApplication?.processIdentifier
        },
        /// Whether Pastry's own window is open, and so stays on screen while
        /// something is pasted elsewhere.
        isWindowOpen: @escaping () -> Bool = { false },
        hide: @escaping () -> Void = { NSApp.hide(nil) },
        activate: @escaping (pid_t) -> Void = {
            NSRunningApplication(processIdentifier: $0)?.activate()
        },
        sendPaste: @escaping () -> Bool = { Keystroke.commandV() },
        isTrusted: @escaping () -> Bool = { Accessibility.isTrusted },
        requestTrust: @escaping () -> Void = { Accessibility.requestTrust() },
        delay: Duration = .milliseconds(200)
    ) {
        self.write = write
        self.pastesImmediately = pastesImmediately
        self.frontmostAppPID = frontmostAppPID
        self.isWindowOpen = isWindowOpen
        self.hide = hide
        self.activate = activate
        self.sendPaste = sendPaste
        self.isTrusted = isTrusted
        self.requestTrust = requestTrust
        self.delay = delay
    }

    /// Whether somebody other than the user's own target is in front.
    ///
    /// By process, not by bundle: two instances of one bundle — two TextEdits
    /// from `open -n` — share a name and a bundle URL, and moving between
    /// them is still moving.
    ///
    /// Only a *third* process counts, and Pastry is not one in either
    /// position. In front, because `NSWorkspace.frontmostApplication` lags an
    /// activation — the comment on `AppDelegate.menuWillOpen` records
    /// measuring exactly that — so seeing Pastry means the handoff has not
    /// landed yet, not that the user went anywhere; withholding on it would
    /// withhold every ordinary paste. As the target, because a clip chosen
    /// while Pastry's own Settings window was in front has no other
    /// application to compare against, and hiding Pastry hands focus to
    /// whatever was behind it. Neither is the user going elsewhere.
    ///
    /// Nothing in front is not somebody else either, so it does not count.
    private func hasFocusMoved(from target: pid_t?) -> Bool {
        let ours = ProcessInfo.processInfo.processIdentifier
        guard let target, target != ours else { return false }
        guard let inFront = frontmostAppPID() else { return false }
        return inFront != target && inFront != ours
    }

    /// Suspends until no paste is in flight.
    func waitUntilIdle() async {
        while isPasting { await withCheckedContinuation { idleWaiters.append($0) } }
    }

    /// Gives the keyboard back to the application the user came from.
    ///
    /// By hiding Pastry, unless its window is open: that would vanish with
    /// every paste. Then the application is brought to the front instead.
    private func yieldFocus(to target: pid_t?) {
        if isWindowOpen(), let target { activate(target) } else { hide() }
    }

    /// - Parameter target: the process the clip is meant for, as it was when
    ///   the user chose the clip. The keystroke is withheld if a third
    ///   process is in front by the time it would be sent. Nil asks for no
    ///   such check — but with Pastry's window open there would then be
    ///   nobody to bring to the front, so nothing is typed.
    /// - Parameter typing: false to put the clip on the clipboard and leave
    ///   it there, whatever the setting says. Still a paste in every other
    ///   way: it may not get between another one's write and its keystroke.
    @discardableResult
    func paste(
        _ text: String, into target: pid_t? = nil, typing: Bool = true
    ) async -> PasteOutcome {
        // Two pastes in flight would interleave across the wait: the first
        // would resume after the second had already replaced the pasteboard,
        // and post the second's clip. Reachable once a hotkey can start one.
        guard !isPasting else { return .alreadyPasting }

        // Claimed before the write rather than after it: the write suspends
        // to read the pasteboard first, so a second paste arriving in that
        // window would otherwise pass the guard above.
        isPasting = true
        defer { isPasting = false }

        // The clip goes on the pasteboard either way: without permission the
        // user can still paste it by hand, which is far better than nothing.
        await write(text)

        // Before anything is asked about focus or permission, because when
        // the answer is no none of it applies: nothing is going to be typed,
        // so it does not matter who is in front, Pastry has no reason to hide
        // itself, and there is no keystroke to need permission for. Asking
        // for Accessibility here would be asking for something unused.
        guard typing, pastesImmediately() else { return .copiedOnly }

        // Chosen with Pastry in front and its window open: there is no other
        // application the user could have meant.
        let ours = ProcessInfo.processInfo.processIdentifier
        if isWindowOpen(), (target ?? ours) == ours { return .copiedOnly }

        // Asked here as well as at the end, because the write is the long
        // part and this is the earliest moment the answer is knowable. It
        // also saves hiding Pastry and waiting out the focus settle for a
        // keystroke that is not going to be sent — and before `yieldFocus`
        // Pastry has not touched focus at all, so on the bezel's path, where
        // Pastry was never activated, a third process in front is an
        // unambiguous answer rather than one read around a lag.
        if hasFocusMoved(from: target) { return .focusMoved }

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
        yieldFocus(to: target)

        do {
            // The window server moves focus asynchronously and reports no
            // completion, so the keystroke waits. 0.2 s is Flycut's value.
            try await Task.sleep(for: delay)
        } catch {
            // Cancelled. Falling through would fire the keystroke early, into
            // whatever happens to have focus now — the opposite of stopping.
            return .cancelled
        }

        // With the window open, Pastry still being in front is not only the
        // lag `hasFocusMoved` allows for: ⌘V would go into the search field,
        // or into the clipping being edited. So wait it out, up to a point.
        var waits = 0
        while isWindowOpen(), frontmostAppPID() == ours {
            guard waits < 5 else { return .focusMoved }
            waits += 1
            do { try await Task.sleep(for: delay) } catch { return .cancelled }
        }

        // The sleep can finish while the main actor is busy; a cancellation
        // arriving in that gap cannot make it throw retroactively, so check
        // again rather than typing into whatever has focus now.
        if Task.isCancelled { return .cancelled }

        // Putting the clip on the pasteboard can take seconds, because the
        // write reads what is there first. A user who gives up waiting and
        // switches applications would otherwise have the clip typed into
        // whatever they switched to. The clip is on the pasteboard either
        // way, so withholding the keystroke costs them a ⌘V, and sending it
        // costs them text in the wrong document.
        //
        if hasFocusMoved(from: target) { return .focusMoved }

        return sendPaste() ? .pasted : .keystrokeFailed
    }
}
