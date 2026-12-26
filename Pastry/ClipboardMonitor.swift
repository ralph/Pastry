import Foundation

/// Watches the pasteboard and reports newly copied text as a `Clip`.
///
/// There is no notification for the system pasteboard, so this polls
/// `changeCount` on a loop. The loop is a `Task` rather than a `Timer`: main
/// actor work is dispatched to the main queue, which keeps draining while a
/// menu is tracking, so a clip copied with the status menu open is still seen.
/// A `Timer` would need `.common` run loop modes to manage that, and cannot be
/// torn down from the nonisolated `deinit` of a main-actor class.
@MainActor
final class ClipboardMonitor {
    /// Marker a source application sets on a clip it considers secret.
    /// Honoured unconditionally — see the design spec's privacy section.
    static let concealedType = "org.nspasteboard.ConcealedType"

    private let source: ClipboardSource
    private let frontmostApp: () -> SourceApp?
    private let now: () -> Date
    private let interval: Duration
    /// How long a write will wait for its catch-up; see `write(_:)`.
    private let catchUpLimit: Duration
    private let onCapture: (Clip) -> Void
    private var lastChangeCount: Int
    /// What the change with that count put on the pasteboard, for
    /// `replace(_:with:)`.
    private var lastContents = Contents.unknown

    private enum Contents {
        /// The change was there before this monitor was, so it was never read.
        case unknown
        /// Nil for a change without text, or with text that is not to be read.
        case text(String?)
    }
    /// A change whose text could not be read yet, awaiting one more attempt.
    private var retryingChangeCount: Int?
    private var pollTask: Task<Void, Never>?
    private let screens: any ScreenSleep
    /// Whether the owner wants this monitor running, which is not the same as
    /// whether it is polling: the displays going to sleep pauses the loop
    /// without stopping the monitor.
    private var isStarted = false

    /// Whether the poll loop is live — false between the displays sleeping and
    /// waking, and before `start()` or after `stop()`.
    var isPolling: Bool { pollTask != nil }

    init(
        source: ClipboardSource,
        frontmostApp: @escaping () -> SourceApp? = { SystemFrontmostApp.current() },
        now: @escaping () -> Date = Date.init,
        interval: Duration = .milliseconds(500),
        catchUpLimit: Duration = .seconds(3),
        screens: any ScreenSleep = SystemScreenSleep(),
        onCapture: @escaping (Clip) -> Void
    ) {
        self.source = source
        self.frontmostApp = frontmostApp
        self.now = now
        self.interval = interval
        self.catchUpLimit = catchUpLimit
        self.screens = screens
        self.onCapture = onCapture
        self.lastChangeCount = source.changeCount
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        // Watching first, so a wake between these two lines is still heard.
        watchTheScreens()
        // Starting into a dark screen: the sleep that put it out has already
        // been and gone, so there is no notification coming to pause on and
        // asking is the only way to know. Without this the monitor would poll
        // through exactly the stretch it exists to sit out.
        guard !screens.areAsleep else {
            Log.clipboard.info("displays already asleep, not watching yet")
            return
        }
        startPolling()
    }

    func stop() {
        isStarted = false
        stopPolling()
        screens.stopWatching()
    }

    /// Pauses the loop while the displays are asleep.
    ///
    /// An idle app should be idle. Nobody is there to ask for a clipping and
    /// the pasteboard rarely changes, so for a menu-bar app that runs for
    /// weeks this is the one stretch of polling that buys nothing.
    ///
    /// What it costs is the clips copied in between. On wake the monitor
    /// compares the change count and takes whatever is on the pasteboard
    /// then, so the current contents still arrive — only the values in
    /// between are gone, which for a dark screen is close to hypothetical.
    ///
    /// No "is it still started" guard on waking: `stop()` stops the watch, so
    /// a monitor stopped while the screens were dark is not there to be woken.
    private func watchTheScreens() {
        screens.watch(
            onSleep: { [weak self] in
                guard let self else { return }
                stopPolling()
                // Logged because the pause is otherwise invisible: the only
                // sign of it is a clip that was never captured.
                Log.clipboard.info("displays asleep, pausing the watch")
            },
            onWake: { [weak self] in
                guard let self else { return }
                startPolling()
                Log.clipboard.info("displays awake, watching again")
            }
        )
    }

    private func startPolling() {
        guard pollTask == nil else { return }
        let interval = interval
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                // Dropped without stop() being called: end the loop rather
                // than poll a monitor nobody owns any more.
                guard let self else { return }
                // Polls before it sleeps, so resuming after the displays wake
                // reads the pasteboard at once rather than an interval later.
                // The hotkey goes on working while they are dark, so the
                // bezel can be summoned in the same moment they come back,
                // and it must not open on a history missing the clip that is
                // sitting on the pasteboard. At launch this first poll finds
                // nothing, the change count having been read in init.
                await self.poll()
                // Tolerance lets the kernel coalesce these wakeups with
                // others; this process is otherwise idle all day. A cancelled
                // sleep ends the loop here: swallowing the error would let
                // one more poll run after stop() returned. A sleep that
                // finished before stop() was called cannot be made to throw
                // retroactively, which is what the loop condition is for.
                do {
                    try await Task.sleep(for: interval, tolerance: .milliseconds(100))
                } catch {
                    return
                }
            }
        }
    }

    /// Ends the loop without giving up the monitor: `poll()` is deliberately
    /// not cancellation-aware, so a read already in flight finishes and its
    /// clip still lands.
    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    /// Puts text on the pasteboard without recording it again.
    ///
    /// Polls first, because the write destroys what it replaces. A change the
    /// loop has not reached yet is on the pasteboard and this is the last
    /// moment it can be read: moving the high-water mark past it instead
    /// loses the clipping for good, the next poll seeing nothing new. The
    /// window is normally one interval, and longer when a read is slow.
    ///
    /// It costs nothing when there is nothing to catch up on, which is almost
    /// always: with the change count unmoved `poll()` returns on it without
    /// reading. The other case makes the paste wait for that read, which is
    /// the right way round.
    ///
    /// Twice, because one poll is not always a catch-up. A poll whose read
    /// the pasteboard moved under discards it and leaves the change for the
    /// next poll; a poll that found the count bumped but no text yet keeps it
    /// for one more cycle. Both are right on the loop, where another cycle is
    /// coming. Here there is none — the write is the end of this clipping —
    /// so the second poll is that cycle. It also gives a producer that was
    /// slow to supply its data a second chance to be read.
    ///
    /// Then one call rather than "write, then remember to suppress": the
    /// change count comes back from the write itself, so a copy the user
    /// makes between the two cannot be swallowed either, and no caller can
    /// forget the second step.
    ///
    /// And bounded, because a paste is waiting on it. A pasteboard read
    /// cannot be cancelled — `NSPasteboard.string(forType:)` is synchronous
    /// and ignores cancellation — so a provider that never answers would hold
    /// this call open for the rest of the process, and with it the claim
    /// `Paster` makes for the duration of a paste. Pasting and the bezel
    /// would both stop working, silently, until a relaunch. Three seconds is
    /// past anything a legitimate read takes, and losing one clipping is
    /// better than losing the paste that was asked for.
    ///
    /// What is given up is the waiting, not the read: it goes on and lands
    /// into nothing, its poll discarding the result because the write has
    /// moved the change count on by then.
    func write(_ text: String) async {
        await catchUp()
        put(text)
    }

    private func put(_ text: String) {
        lastChangeCount = source.write(text)
        lastContents = .text(text)
    }

    /// Replaces `old` on the pasteboard, if that is what it holds.
    ///
    /// For a clipping that was edited: taking a password out of it would be
    /// worth little with the password still one ⌘V away. Anything else on the
    /// pasteboard is something the user copied since, and stays.
    ///
    /// Almost always answered from memory. Only what was copied before launch
    /// has to be read, and that read can take as long as it likes: unlike a
    /// paste, nothing waits for this.
    func replace(_ old: String, with new: String) async {
        await catchUp()

        let changeCount = lastChangeCount
        guard source.changeCount == changeCount else { return }
        if case .unknown = lastContents {
            guard !source.hasType(Self.concealedType) else { return }
            let text = await source.string()
            // Nobody else has written or polled in the meantime, or what was
            // read may not be what is there now.
            guard source.changeCount == changeCount, lastChangeCount == changeCount else { return }
            lastContents = .text(text)
        }

        guard case .text(old) = lastContents else { return }
        put(new)
    }

    /// Runs the two polls, and stops waiting for them after `catchUpLimit`.
    ///
    /// Returns at once when the pasteboard holds nothing unseen, which is
    /// almost every paste. That is not for speed: the race below reaches the
    /// write a turn of the main actor later than the change count it last
    /// looked at, and a copy landing inside that turn would be written over
    /// and lost — the very thing `write(_:)` exists to prevent. With no read
    /// to bound there is no reason to open that gap at all. It stays open in
    /// the case that does read, where it is a fraction of a wait that already
    /// involves one.
    ///
    /// A stream rather than a continuation: both arms can finish, and
    /// resuming a continuation twice is a crash, while a second yield to a
    /// stream nobody is reading is dropped. It leans on `makeStream`'s
    /// default unbounded buffering, because both arms can yield before the
    /// loop starts iterating and only unbounded buffering promises the first
    /// yield survives. A `bufferingPolicy` that dropped it would hang the
    /// write for ever — this bug, reintroduced by a tidy-up.
    ///
    /// Not a task group either: a group awaits its children on the way out,
    /// and the read is exactly the child that will not come back.
    ///
    /// Cancelling the task that called this ends the wait early, an
    /// `AsyncStream` terminating on consumer cancellation, and the write
    /// would then go ahead with no catch-up at all. Nothing cancels it today
    /// — the only path here is the unretained `Task` in
    /// `AppDelegate.choose` — so anything that starts holding on to that task
    /// has to deal with this.
    private func catchUp() async {
        guard source.changeCount != lastChangeCount else { return }

        // Copied out so the timer does not capture self. It inherits the main
        // actor regardless, which makes the limit "that long, plus however
        // long the actor stays busy" rather than a hard bound — checked with
        // MainActor.assertIsolated, not assumed.
        let limit = catchUpLimit
        let (finished, report) = AsyncStream<Void>.makeStream()
        let polls = Task { @MainActor [weak self] in
            await self?.poll()
            // Abandoned, so the second poll is not wanted: the write has
            // already happened, and polling now would spend one of the two
            // attempts `poll()` gives a change whose text is not readable
            // yet — on some later clipping, which would then be written off
            // after one failed read by the loop instead of two and lost.
            // The read itself is still not cancellable; this only stops the
            // task going on to do more.
            guard !Task.isCancelled else { return }
            await self?.poll()
            report.yield()
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            report.yield()
        }
        for await _ in finished { break }
        // Both arms cancelled rather than left to finish: otherwise every
        // paste leaves a task sleeping out the rest of the limit behind it,
        // and an abandoned catch-up goes on polling after the write.
        polls.cancel()
        timer.cancel()
        report.finish()
    }

    /// Reads the pasteboard, and captures what is on it if it is new.
    ///
    /// Internal rather than private for the reason `StatusMenu.searchField`
    /// is: the polling rules are tested by driving this directly. Inside the
    /// app it is reached only by the loop and by `write(_:)`.
    func poll() async {
        let changeCount = source.changeCount
        let seenBeforeReading = lastChangeCount
        guard changeCount != seenBeforeReading else { return }

        if source.hasType(Self.concealedType) {
            lastChangeCount = changeCount
            lastContents = .text(nil)
            retryingChangeCount = nil
            return
        }

        let read = await source.string()

        // Reading suspends, and two things can happen while it does.
        //
        // One is `write(_:)` — choosing a menu row does exactly that. Its
        // change count is the current one now, so writing this poll's older
        // count back would un-suppress the paste and capture Pastry's own
        // clip on the next cycle. This also catches another poll having
        // captured the same change first, which leaves the count moved while
        // the pasteboard itself has not.
        guard lastChangeCount == seenBeforeReading else { return }

        // The other is somebody copying. `NSPasteboard` reads what is on it
        // when the read runs, not what was on it when this poll decided to
        // read, so the text that came back may belong to the newer change —
        // which is why Apple's own advice is to compare the change count
        // either side of a read. It cannot be told apart from the older text,
        // so it is not worth guessing: drop it, and the next poll takes the
        // newer change knowing what it is reading.
        guard source.changeCount == changeCount else { return }

        guard let text = read else {
            // A writer bumps the change count with clearContents() before it
            // supplies the data, so a poll landing in that gap sees no text.
            // Give it one more cycle before writing the change off, rather
            // than losing the clip permanently — but only one, so a clip that
            // genuinely holds no text is not re-read on every poll for as
            // long as it sits on the pasteboard.
            if retryingChangeCount == changeCount {
                lastChangeCount = changeCount
                lastContents = .text(nil)
                retryingChangeCount = nil
            } else {
                retryingChangeCount = changeCount
            }
            return
        }

        lastChangeCount = changeCount
        lastContents = .text(text)
        retryingChangeCount = nil
        guard !text.isEmpty else { return }

        onCapture(Clip(text: text, source: frontmostApp(), date: now()))
    }
}
