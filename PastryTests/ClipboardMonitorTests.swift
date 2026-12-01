import AppKit
import Foundation
import Testing
@testable import Pastry

/// A pasteboard whose contents the test sets directly.
@MainActor
private final class FakeClipboard: ClipboardSource {
    var changeCount = 0
    private var contents: String?
    private var presentTypes: Set<String> = ["public.utf8-plain-text"]

    func hasType(_ type: String) -> Bool { presentTypes.contains(type) }

    /// When set, the next read fails, mimicking a writer that has bumped the
    /// change count but not yet supplied its data.
    var failNextRead = false

    /// How many times the monitor asked for the text.
    private(set) var readCount = 0

    /// Runs while `string()` is "suspended", so a test can land another
    /// pasteboard operation in the middle of a read.
    var duringRead: (() -> Void)?

    func string() async -> String? {
        readCount += 1
        if let duringRead {
            self.duringRead = nil
            duringRead()
        }
        if failNextRead {
            failNextRead = false
            return nil
        }
        return contents
    }

    @discardableResult
    func write(_ text: String) -> Int {
        contents = text
        presentTypes = ["public.utf8-plain-text"]
        changeCount += 1
        return changeCount
    }

    /// Mimics another application copying: new contents and a bumped count.
    func copy(_ text: String?, types: Set<String> = ["public.utf8-plain-text"]) {
        contents = text
        presentTypes = types
        changeCount += 1
    }
}

@Suite("ClipboardMonitor")
@MainActor
struct ClipboardMonitorTests {
    private let epoch = Date(timeIntervalSince1970: 1_700_000_000)

    /// A centre of its own rather than `NSWorkspace`'s, so a test can post
    /// the screen notifications nothing outside the system can post, and so
    /// no test can register on the real one.
    private func makeMonitor(
        app: SourceApp? = SourceApp(name: "Safari", bundleURL: nil),
        interval: Duration = .milliseconds(500),
        screens: NotificationCenter = NotificationCenter(),
        onCapture: @escaping (Clip) -> Void
    ) -> (FakeClipboard, ClipboardMonitor) {
        let clipboard = FakeClipboard()
        let monitor = ClipboardMonitor(
            source: clipboard,
            frontmostApp: { app },
            now: { Date(timeIntervalSince1970: 1_700_000_000) },
            interval: interval,
            screenNotifications: screens,
            onCapture: onCapture
        )
        return (clipboard, monitor)
    }

    @Test("captures nothing when the pasteboard has not changed")
    func noChangeNoCapture() async {
        var captured: [Clip] = []
        let (_, monitor) = makeMonitor { captured.append($0) }
        await monitor.poll()
        await monitor.poll()
        #expect(captured.isEmpty)
    }

    @Test("captures newly copied text")
    func capturesNewText() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("hello")
        await monitor.poll()
        #expect(captured.map(\.text) == ["hello"])
    }

    @Test("stamps the captured clip with the frontmost app and the current time")
    func stampsSourceAndTime() async {
        var captured: [Clip] = []
        let url = URL(fileURLWithPath: "/Applications/Safari.app")
        let (clipboard, monitor) = makeMonitor(
            app: SourceApp(name: "Safari", bundleURL: url)
        ) { captured.append($0) }
        clipboard.copy("hello")
        await monitor.poll()
        #expect(captured.first?.appName == "Safari")
        #expect(captured.first?.appBundleURL == url)
        #expect(captured.first?.date == epoch)
    }

    @Test("captures even when the frontmost app cannot be identified")
    func capturesWithoutAnIdentifiableApp() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor(app: nil) { captured.append($0) }
        clipboard.copy("hello")
        await monitor.poll()
        #expect(captured.map(\.text) == ["hello"])
        #expect(captured.first?.appName == nil)
    }

    @Test("captures one copy only once however often it polls")
    func capturesEachChangeOnce() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("hello")
        await monitor.poll()
        await monitor.poll()
        await monitor.poll()
        #expect(captured.map(\.text) == ["hello"])
    }

    @Test("skips a clip the source marked concealed")
    func skipsConcealedClip() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("hunter2", types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"])
        await monitor.poll()
        #expect(captured.isEmpty)
    }

    @Test("keeps working after a concealed clip")
    func recoversAfterConcealedClip() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("hunter2", types: ["org.nspasteboard.ConcealedType"])
        await monitor.poll()
        clipboard.copy("ordinary")
        await monitor.poll()
        #expect(captured.map(\.text) == ["ordinary"])
    }

    @Test("skips a change carrying no text")
    func skipsNonText() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy(nil, types: ["public.png"])
        await monitor.poll()
        #expect(captured.isEmpty)
    }

    @Test("skips empty text")
    func skipsEmptyText() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("")
        await monitor.poll()
        #expect(captured.isEmpty)
    }

    @Test("does not record the clip it wrote itself")
    func ignoresOwnWrite() async {
        var captured: [Clip] = []
        let (_, monitor) = makeMonitor { captured.append($0) }
        monitor.write("pasted by Pastry")
        await monitor.poll()
        #expect(captured.isEmpty)
    }

    @Test("captures the next real copy after one of its own writes")
    func capturesAfterOwnWrite() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        monitor.write("pasted by Pastry")
        await monitor.poll()
        clipboard.copy("typed by the user")
        await monitor.poll()
        #expect(captured.map(\.text) == ["typed by the user"])
    }

    /// A writer bumps the change count with clearContents() before supplying
    /// its data. Consuming the change on that first failed read would lose the
    /// clip for good.
    @Test("retries a change whose text was not readable yet")
    func retriesAnUnreadableChange() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("arrives a moment late")
        clipboard.failNextRead = true
        await monitor.poll()
        #expect(captured.isEmpty)
        await monitor.poll()
        #expect(captured.map(\.text) == ["arrives a moment late"])
    }

    /// Otherwise a clip holding no text at all would be re-read twice a second
    /// for as long as it sat on the pasteboard.
    @Test("stops retrying a change that never yields text")
    func stopsRetryingAChangeWithNoText() async {
        let (clipboard, monitor) = makeMonitor { _ in }
        clipboard.copy(nil, types: ["public.png"])

        for _ in 0..<5 {
            await monitor.poll()
        }

        // Two reads: the first poll, then the one retry. After that the change
        // is written off and the remaining polls take the change-count
        // early-out, so an image sitting on the pasteboard is not re-read
        // twice a second for as long as it is there.
        #expect(clipboard.readCount == 2)
    }

    /// Reading the pasteboard suspends, and choosing a menu row writes during
    /// that window. Restoring the poll's older change count afterwards would
    /// un-suppress the write and capture Pastry's own paste on the next cycle.
    @Test("a write landing during a slow read keeps its suppression")
    func writeDuringASlowReadKeepsSuppression() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("something the user copied")
        clipboard.duringRead = { [monitor] in monitor.write("pasted by Pastry") }

        await monitor.poll()
        await monitor.poll()

        #expect(captured.isEmpty)
    }

    /// The old two-step contract — write, then suppress — could swallow a copy
    /// the user made in between. Writing and suppressing are now one call.
    @Test("a copy racing its own write is still captured")
    func doesNotSwallowACopyRacingTheWrite() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        monitor.write("pasted by Pastry")
        clipboard.copy("user copied this a moment later")
        await monitor.poll()
        #expect(captured.map(\.text) == ["user copied this a moment later"])
    }

    // MARK: - Sleeping with the displays

    private func screensSleep(_ screens: NotificationCenter) {
        screens.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
    }

    private func screensWake(_ screens: NotificationCenter) {
        screens.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
    }

    /// Waits for something the poll loop will do, rather than sleeping for a
    /// guessed interval and hoping. Returns as soon as it is true.
    private func until(
        _ condition: () -> Bool,
        within limit: Duration = .seconds(2)
    ) async {
        let deadline = ContinuousClock.now.advanced(by: limit)
        while !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    @Test("stops polling while the displays are asleep")
    func pausesWhileTheScreensSleep() {
        let screens = NotificationCenter()
        let (_, monitor) = makeMonitor(screens: screens) { _ in }
        monitor.start()
        defer { monitor.stop() }

        #expect(monitor.isPolling)

        screensSleep(screens)
        #expect(!monitor.isPolling)

        screensWake(screens)
        #expect(monitor.isPolling)
    }

    /// Starting an already-started monitor does nothing, and the pause is no
    /// exception: the displays own whether it is polling, so a second
    /// `start()` while they are dark must not override them.
    @Test("a second start while the displays are asleep changes nothing")
    func startingAgainWhileAsleep() {
        let screens = NotificationCenter()
        let (_, monitor) = makeMonitor(screens: screens) { _ in }
        monitor.start()
        defer { monitor.stop() }
        screensSleep(screens)

        monitor.start()

        #expect(!monitor.isPolling)
    }

    /// Stopping is the owner's decision and outlasts the screens: a monitor
    /// stopped while they were dark must not come back on when they wake.
    @Test("stays stopped through a wake")
    func stopOutlastsAWake() {
        let screens = NotificationCenter()
        let (_, monitor) = makeMonitor(screens: screens) { _ in }
        monitor.start()
        screensSleep(screens)

        monitor.stop()
        screensWake(screens)

        #expect(!monitor.isPolling)
    }

    /// The point of the pause, and its cost: nothing is captured while the
    /// screens are dark, and what is on the pasteboard when they come back
    /// still arrives. The values in between are gone, which is the deliberate
    /// part — see the comment on `observeScreens`.
    @Test("captures on waking what was copied in the dark")
    func capturesOnWake() async {
        var captured: [Clip] = []
        let screens = NotificationCenter()
        // Short enough that "nothing happened" below means a dozen polls did
        // not happen, rather than that one was not due yet.
        let (clipboard, monitor) = makeMonitor(interval: .milliseconds(10), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }

        screensSleep(screens)
        clipboard.copy("copied while the screen was off")
        try? await Task.sleep(for: .milliseconds(120))
        #expect(captured.isEmpty)

        screensWake(screens)
        await until { !captured.isEmpty }
        #expect(captured.map(\.text) == ["copied while the screen was off"])
    }

    /// Waking polls at once rather than an interval later. The hotkey goes on
    /// working while the displays are dark, so the bezel can be summoned in
    /// the same moment they come back, and it must not open on a history
    /// missing the clip that is sitting on the pasteboard.
    @Test("polls the moment the displays wake, not an interval later")
    func wakingPollsAtOnce() async {
        var captured: [Clip] = []
        let screens = NotificationCenter()
        // A minute, so nothing but an immediate poll can satisfy this.
        let (clipboard, monitor) = makeMonitor(interval: .seconds(60), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }

        screensSleep(screens)
        clipboard.copy("waiting on the pasteboard")
        screensWake(screens)

        await until { !captured.isEmpty }
        #expect(captured.map(\.text) == ["waiting on the pasteboard"])
    }

    /// A copy landing in the same moment as the sleep notification is not
    /// dropped: pausing cancels the loop, and `poll()` does not consult
    /// cancellation, so a read already in flight finishes and its clip lands.
    @Test("keeps a capture that was already reading when the screens slept")
    func sleepKeepsAReadInFlight() async {
        var captured: [Clip] = []
        let screens = NotificationCenter()
        // Long enough that the loop's own polling cannot race the one below:
        // it polls once at start(), finds nothing, and then waits a minute.
        let (clipboard, monitor) = makeMonitor(interval: .seconds(60), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }
        // Lets that first poll run and find nothing before the copy below,
        // so the only poll that sees the copy is this test's own.
        try? await Task.sleep(for: .milliseconds(20))

        clipboard.copy("copied as the screen went off")
        clipboard.duringRead = { self.screensSleep(screens) }
        await monitor.poll()

        #expect(!monitor.isPolling)
        #expect(captured.map(\.text) == ["copied as the screen went off"])
    }
}
