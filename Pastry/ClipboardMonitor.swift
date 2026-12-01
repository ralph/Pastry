import AppKit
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
    private let onCapture: (Clip) -> Void
    private var lastChangeCount: Int
    /// A change whose text could not be read yet, awaiting one more attempt.
    private var retryingChangeCount: Int?
    private var pollTask: Task<Void, Never>?
    private let screenNotifications: NotificationCenter
    private var screenObservers: [any NSObjectProtocol] = []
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
        // NSWorkspace's own centre, which is not `NotificationCenter.default`
        // and cannot be posted to from outside the system — hence the seam.
        screenNotifications: NotificationCenter = NSWorkspace.shared.notificationCenter,
        onCapture: @escaping (Clip) -> Void
    ) {
        self.source = source
        self.frontmostApp = frontmostApp
        self.now = now
        self.interval = interval
        self.screenNotifications = screenNotifications
        self.onCapture = onCapture
        self.lastChangeCount = source.changeCount
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        observeScreens()
        startPolling()
    }

    func stop() {
        isStarted = false
        stopPolling()
        for observer in screenObservers { screenNotifications.removeObserver(observer) }
        screenObservers = []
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
    /// `screensDidSleep` rather than `willSleep`: a machine can sit awake
    /// with its display off for hours, and that is the stretch worth having.
    /// It also means a laptop in clamshell mode driving an external display
    /// never pauses, because its screens have not slept.
    private func observeScreens() {
        screenObservers = [
            screenNotifications.addObserver(
                forName: NSWorkspace.screensDidSleepNotification,
                object: nil,
                // No queue, so each runs where it is posted — the main
                // thread, which is where NSWorkspace posts these.
                queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.stopPolling()
                    // Logged because the pause is otherwise invisible: the
                    // only sign of it is a clip that was never captured.
                    Log.clipboard.info("displays asleep, pausing the watch")
                }
            },
            screenNotifications.addObserver(
                forName: NSWorkspace.screensDidWakeNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                // No "is it still started" guard: `stop()` takes these
                // observers off, so a monitor stopped while the screens were
                // dark is not here to be woken.
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.startPolling()
                    Log.clipboard.info("displays awake, watching again")
                }
            },
        ]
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
    /// One call rather than "write, then remember to suppress": the change
    /// count comes back from the write itself, so a copy the user makes in
    /// between cannot be swallowed, and no caller can forget the second step.
    func write(_ text: String) {
        lastChangeCount = source.write(text)
    }

    func poll() async {
        let changeCount = source.changeCount
        let seenBeforeReading = lastChangeCount
        guard changeCount != seenBeforeReading else { return }

        if source.hasType(Self.concealedType) {
            lastChangeCount = changeCount
            retryingChangeCount = nil
            return
        }

        let read = await source.string()

        // Reading suspends, and write(_:) can land while it does — choosing a
        // menu row does exactly that. Its change count is the current one now,
        // so writing this poll's older count back would un-suppress the paste
        // and capture Pastry's own clip on the next cycle.
        guard lastChangeCount == seenBeforeReading else { return }

        guard let text = read else {
            // A writer bumps the change count with clearContents() before it
            // supplies the data, so a poll landing in that gap sees no text.
            // Give it one more cycle before writing the change off, rather
            // than losing the clip permanently — but only one, so a clip that
            // genuinely holds no text is not re-read on every poll for as
            // long as it sits on the pasteboard.
            if retryingChangeCount == changeCount {
                lastChangeCount = changeCount
                retryingChangeCount = nil
            } else {
                retryingChangeCount = changeCount
            }
            return
        }

        lastChangeCount = changeCount
        retryingChangeCount = nil
        guard !text.isEmpty else { return }

        onCapture(Clip(text: text, source: frontmostApp(), date: now()))
    }
}
