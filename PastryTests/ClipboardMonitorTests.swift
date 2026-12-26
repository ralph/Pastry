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
    /// pasteboard operation in the middle of a read. Asynchronous because
    /// writing is: it reads the pasteboard before replacing it.
    var duringRead: (() async -> Void)?

    /// Set before the read that should park. It parks there until
    /// `releaseTheRead()`, which is how a test gets a second read to arrive
    /// while the first is still going — the fake is otherwise too quick to
    /// overlap anything.
    var holdsTheRead = false
    private var held: CheckedContinuation<Void, Never>?

    /// Disarms as well as resumes: a read that has not started yet would
    /// otherwise park after the test had finished waiting for it, with
    /// nobody left to let it go.
    func releaseTheRead() {
        holdsTheRead = false
        held?.resume()
        held = nil
    }

    func string() async -> String? {
        readCount += 1
        if let duringRead {
            self.duringRead = nil
            await duringRead()
        }
        if holdsTheRead {
            holdsTheRead = false
            await withCheckedContinuation { held = $0 }
        }
        if failNextRead {
            failNextRead = false
            return nil
        }
        return contents
    }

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

/// The displays, driven by the test instead of by the system.
@MainActor
private final class FakeScreens: ScreenSleep {
    private var onSleep: (@MainActor () -> Void)?
    private var onWake: (@MainActor () -> Void)?

    /// Set before `start()` to begin with the screens already dark; kept in
    /// step by `sleep()` and `wake()` after that.
    var areAsleep = false

    func watch(
        onSleep: @escaping @Sendable @MainActor () -> Void,
        onWake: @escaping @Sendable @MainActor () -> Void
    ) {
        self.onSleep = onSleep
        self.onWake = onWake
    }

    func stopWatching() {
        onSleep = nil
        onWake = nil
    }

    func sleep() {
        areAsleep = true
        onSleep?()
    }

    func wake() {
        areAsleep = false
        onWake?()
    }
}

@Suite("ClipboardMonitor")
@MainActor
struct ClipboardMonitorTests {
    private let epoch = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeMonitor(
        app: SourceApp? = SourceApp(name: "Safari", bundleURL: nil),
        interval: Duration = .milliseconds(500),
        // Out of reach by default. The limit is not what most of these
        // tests are about, and 234 of them share one main actor — a test
        // that raced a real deadline would flake rather than fail.
        catchUpLimit: Duration = .seconds(60),
        screens: FakeScreens = FakeScreens(),
        onCapture: @escaping (Clip) -> Void
    ) -> (FakeClipboard, ClipboardMonitor) {
        let clipboard = FakeClipboard()
        let monitor = ClipboardMonitor(
            source: clipboard,
            frontmostApp: { app },
            now: { Date(timeIntervalSince1970: 1_700_000_000) },
            interval: interval,
            catchUpLimit: catchUpLimit,
            screens: screens,
            onCapture: onCapture
        )
        return (clipboard, monitor)
    }

    /// Waits for something another task will do, rather than sleeping for a
    /// guessed interval and hoping. Returns as soon as it is true, and is
    /// bounded so that code which never satisfies it fails this test rather
    /// than hanging the run.
    private func until(
        _ condition: () -> Bool,
        within limit: Duration = .seconds(2)
    ) async {
        let deadline = ContinuousClock.now.advanced(by: limit)
        while !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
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
        await monitor.write("pasted by Pastry")
        await monitor.poll()
        #expect(captured.isEmpty)
    }

    @Test("captures the next real copy after one of its own writes")
    func capturesAfterOwnWrite() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        await monitor.write("pasted by Pastry")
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
    /// that window — so both things the write has to get right happen at
    /// once. Pastry's own clip must not be captured: restoring the poll's
    /// older change count afterwards would un-suppress it. And the clipping
    /// being read must survive: it is about to be written over.
    @Test("a write landing during a slow read keeps the copy, not its own clip")
    func writeDuringASlowReadKeepsTheCopy() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("something the user copied")
        clipboard.duringRead = { [monitor] in await monitor.write("pasted by Pastry") }

        await monitor.poll()
        await monitor.poll()

        // The user's copy, kept by the write's own poll; not Pastry's clip.
        #expect(captured.map(\.text) == ["something the user copied"])
    }

    /// The old two-step contract — write, then suppress — could swallow a copy
    /// the user made in between. Writing and suppressing are now one call.
    @Test("a copy racing its own write is still captured")
    func doesNotSwallowACopyRacingTheWrite() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        await monitor.write("pasted by Pastry")
        clipboard.copy("user copied this a moment later")
        await monitor.poll()
        #expect(captured.map(\.text) == ["user copied this a moment later"])
    }

    /// Why the write polls first: see `ClipboardMonitor.write(_:)`. This is
    /// the plain statement of what that fix claims.
    @Test("a write does not swallow a change nobody polled yet")
    func writeDoesNotSwallowAnUnpolledChange() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }

        clipboard.copy("copied but not yet polled")
        await monitor.write("something Pastry put on the pasteboard")
        await monitor.poll()

        #expect(captured.map(\.text) == ["copied but not yet polled"])
    }

    /// A poll whose read the pasteboard moved under discards it and leaves
    /// the change for the next poll. On the write path there is no next poll,
    /// the write being about to destroy the clipping, so the write polls
    /// twice. Without that the copy which overtook the read is lost — the
    /// bug this whole change is about, in a narrower window.
    @Test("catches up again when a copy overtakes the catch-up read")
    func writeCatchesUpAfterAnOvertakenRead() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("the one being read")
        clipboard.duringRead = { clipboard.copy("overtook the catch-up") }

        await monitor.write("pasted by Pastry")

        // The overtaken read is discarded, so its clipping is gone either
        // way: its text cannot be told from the newer one's. The copy that
        // overtook it is what must survive.
        #expect(captured.map(\.text) == ["overtook the catch-up"])
    }

    /// A producer bumps the change count with clearContents() before it
    /// supplies the data, and the write cannot wait for a clipping that may
    /// never yield text. The second poll is the one extra chance it gets.
    @Test("takes a clipping whose text arrived between the two polls")
    func writeTakesTextThatArrivedLate() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }
        clipboard.copy("supplied a moment late")
        clipboard.failNextRead = true

        await monitor.write("pasted by Pastry")

        #expect(captured.map(\.text) == ["supplied a moment late"])
    }

    /// A paste waits for the catch-up, and a pasteboard read cannot be
    /// cancelled. A provider that never answers would therefore hold the
    /// write open for the rest of the process — and with it the claim
    /// `Paster` makes for a paste — so pasting and the bezel would stop
    /// working until a relaunch. The catch-up gives up instead.
    ///
    /// Driven from a task, and waited for by its effect rather than by
    /// awaiting the write: without the limit the write never returns, and
    /// this has to fail rather than hang the run.
    ///
    /// The limit is zero, so no wall-clock time is under test — only that the
    /// limit is honoured at all. An earlier version gave it 50 ms and failed
    /// on CI, where the whole suite shares one main actor and tests that take
    /// no time here took three seconds there; 50 ms of sleep never got its
    /// turn inside the wait below. The same reason `PasterTests` pastes with
    /// `delay: .zero`.
    @Test("gives up on a catch-up read that never comes back")
    func writeGivesUpOnAStuckRead() async {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor(catchUpLimit: .zero) {
            captured.append($0)
        }
        clipboard.copy("the read that never lands")
        clipboard.holdsTheRead = true

        let written = Task { await monitor.write("pasted by Pastry") }
        // The copy took the count to 1; the write takes it to 2. Generous,
        // because this waits for a scheduling hop on a contended actor, not
        // for a duration.
        await until({ clipboard.changeCount == 2 }, within: .seconds(5))

        #expect(clipboard.changeCount == 2, "the write never happened: the catch-up did not give up")
        #expect(clipboard.readCount == 1, "the catch-up never got as far as reading")
        #expect(captured.isEmpty, "nothing could be captured: the read never returned")

        // Let the abandoned read finish rather than leaving it parked. What
        // it does on resuming is deliberately not asserted here: `write` has
        // already returned, so awaiting the task below does not wait for the
        // read. That a resumed read lands into nothing is the change-count
        // guard's doing, and `dropsAReadOvertakenByACopy` is what pins it.
        // Something arrives after the write, so the abandoned poll has
        // something it *could* read. Without it the poll returns on the
        // change count and the assertion below passes either way — which is
        // how the first version of it passed against the regression.
        clipboard.copy("arrived after the paste")

        clipboard.releaseTheRead()
        await written.value

        // And the catch-up stops there rather than going on to its second
        // poll, which would spend one of the two attempts a change gets when
        // its text is not readable yet. Waiting for the wrong outcome,
        // because the right one is the absence of a read.
        await until({ clipboard.readCount > 1 }, within: .milliseconds(500))
        #expect(clipboard.readCount == 1, "the abandoned catch-up polled again after the write")
    }

    /// A read the pasteboard moved under cannot be trusted: `NSPasteboard`
    /// returns what is on it when the read runs, so the text may belong to
    /// the newer change and there is no telling it from the older one. It is
    /// dropped, and the next poll takes the newer change knowing what it is.
    @Test("drops a read that a copy overtook, and takes the copy next")
    func dropsAReadOvertakenByACopy() async throws {
        var captured: [Clip] = []
        let (clipboard, monitor) = makeMonitor { captured.append($0) }

        clipboard.holdsTheRead = true
        clipboard.copy("the one being read")
        let parked = Task { await monitor.poll() }
        await until { clipboard.readCount == 1 }
        try #require(clipboard.readCount == 1, "the first read never parked")

        clipboard.copy("the copy that overtook it")
        clipboard.releaseTheRead()
        await parked.value
        #expect(captured.isEmpty)

        await monitor.poll()

        #expect(captured.map(\.text) == ["the copy that overtook it"])
    }

    // MARK: - Sleeping with the displays

    @Test("stops polling while the displays are asleep")
    func pausesWhileTheScreensSleep() {
        let screens = FakeScreens()
        let (_, monitor) = makeMonitor(screens: screens) { _ in }
        monitor.start()
        defer { monitor.stop() }

        #expect(monitor.isPolling)

        screens.sleep()
        #expect(!monitor.isPolling)

        screens.wake()
        #expect(monitor.isPolling)
    }

    /// Watching only ever reports the next change, so a monitor started while
    /// the displays are already dark has no sleep notification coming: it has
    /// to ask, or it polls through the whole stretch it exists to sit out.
    @Test("does not start polling into a dark screen")
    func startingWhileAlreadyAsleep() {
        let screens = FakeScreens()
        screens.areAsleep = true
        let (_, monitor) = makeMonitor(screens: screens) { _ in }

        monitor.start()
        defer { monitor.stop() }

        #expect(!monitor.isPolling)

        screens.wake()
        #expect(monitor.isPolling)
    }

    /// Starting an already-started monitor does nothing, and the pause is no
    /// exception: the displays own whether it is polling, so a second
    /// `start()` while they are dark must not override them.
    @Test("a second start while the displays are asleep changes nothing")
    func startingAgainWhileAsleep() {
        let screens = FakeScreens()
        let (_, monitor) = makeMonitor(screens: screens) { _ in }
        monitor.start()
        defer { monitor.stop() }
        screens.sleep()

        monitor.start()

        #expect(!monitor.isPolling)
    }

    /// Stopping is the owner's decision and outlasts the screens: a monitor
    /// stopped while they were dark must not come back on when they wake.
    @Test("stays stopped through a wake")
    func stopOutlastsAWake() {
        let screens = FakeScreens()
        let (_, monitor) = makeMonitor(screens: screens) { _ in }
        monitor.start()
        screens.sleep()

        monitor.stop()
        screens.wake()

        #expect(!monitor.isPolling)
    }

    /// The cost of the pause. What is on the pasteboard when the screens come
    /// back still arrives — that is `wakingPollsAtOnce`.
    @Test("captures nothing while the displays are asleep")
    func capturesNothingWhileAsleep() async {
        var captured: [Clip] = []
        let screens = FakeScreens()
        // Short enough that "nothing happened" below means a dozen polls did
        // not happen, rather than that one was not due yet.
        let (clipboard, monitor) = makeMonitor(interval: .milliseconds(10), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }

        screens.sleep()
        clipboard.copy("copied while the screen was off")
        try? await Task.sleep(for: .milliseconds(120))

        #expect(captured.isEmpty)
    }

    /// The case this was filed for: a slow read spanning a display sleep and
    /// the wake after it, which is the one way two reads can be in flight
    /// together — the pause leaves the first running and the wake starts
    /// another at once. The clip waiting on the pasteboard at wake arrives,
    /// once, and the overtaken read adds nothing.
    @Test("takes the clip waiting at wake exactly once, over a slow read")
    func sleepAndWakeDuringASlowRead() async throws {
        var captured: [Clip] = []
        let screens = FakeScreens()
        let (clipboard, monitor) = makeMonitor(interval: .milliseconds(10), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }

        clipboard.holdsTheRead = true
        clipboard.copy("read as the screen went dark")
        await until { clipboard.readCount == 1 }
        try #require(clipboard.readCount == 1, "the first read never parked")

        screens.sleep()
        clipboard.copy("copied while the screen was dark")
        screens.wake()
        clipboard.releaseTheRead()

        await until { !captured.isEmpty }
        // Long enough for several more polls, so a second capture would show.
        try? await Task.sleep(for: .milliseconds(60))

        #expect(captured.map(\.text) == ["copied while the screen was dark"])
    }

    /// Two reads can be in flight for the same change: a slow read, the
    /// displays sleeping and waking, and nobody copying in between. The first
    /// to finish captures, and the second must not capture it again — which
    /// the change count cannot tell on its own, the pasteboard not having
    /// moved. That is what the older of the two guards is for.
    @Test("captures one change once, even read twice")
    func overlappingReadsOfOneChange() async throws {
        var captured: [Clip] = []
        let screens = FakeScreens()
        let (clipboard, monitor) = makeMonitor(interval: .milliseconds(10), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }

        clipboard.holdsTheRead = true
        clipboard.copy("copied once")
        await until { clipboard.readCount == 1 }
        try #require(clipboard.readCount == 1, "the first read never parked")

        screens.sleep()
        screens.wake()

        // The wake's poll has to land while the first read is still parked.
        // Released first, it would capture and leave the wake poll nothing to
        // read, and the two would never have overlapped at all.
        await until { !captured.isEmpty }
        try #require(captured.count == 1, "the wake never polled")

        clipboard.releaseTheRead()
        // Long enough for several more polls, so a second capture would show.
        try? await Task.sleep(for: .milliseconds(60))

        #expect(captured.map(\.text) == ["copied once"])
    }

    /// Waking polls at once rather than an interval later — see
    /// `startPolling` for why that matters to the bezel.
    @Test("polls the moment the displays wake, not an interval later")
    func wakingPollsAtOnce() async {
        var captured: [Clip] = []
        let screens = FakeScreens()
        // A minute, so nothing but an immediate poll can satisfy this.
        let (clipboard, monitor) = makeMonitor(interval: .seconds(60), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }

        screens.sleep()
        clipboard.copy("waiting on the pasteboard")
        screens.wake()

        await until { !captured.isEmpty }
        #expect(captured.map(\.text) == ["waiting on the pasteboard"])
    }

    /// A copy landing in the same moment as the sleep is not dropped — see
    /// `stopPolling`.
    ///
    /// The read has to be the poll loop's own, because the loop's task is what
    /// the pause cancels. Driving `poll()` from the test instead would prove
    /// nothing: that call runs in the test's task, which nothing cancels, so
    /// the clip would land however cancellation-aware `poll()` became.
    @Test("keeps a capture that was already reading when the screens slept")
    func sleepKeepsAReadInFlight() async {
        var captured: [Clip] = []
        let screens = FakeScreens()
        let (clipboard, monitor) = makeMonitor(interval: .milliseconds(10), screens: screens) {
            captured.append($0)
        }
        monitor.start()
        defer { monitor.stop() }

        // The displays sleep while the loop is inside `source.string()`.
        clipboard.duringRead = { screens.sleep() }
        clipboard.copy("copied as the screen went off")

        await until { !captured.isEmpty }
        #expect(!monitor.isPolling)
        #expect(captured.map(\.text) == ["copied as the screen went off"])
    }

    // MARK: - Replacing

    @Test("replaces what the clipboard holds, without recording it")
    func replacesTheCurrentText() async {
        let clipboard = FakeClipboard()
        var captured: [String] = []
        let monitor = ClipboardMonitor(source: clipboard) { captured.append($0.text) }
        clipboard.copy("user:hunter2")
        await monitor.poll()

        await monitor.replace("user:hunter2", with: "user:")
        #expect(await clipboard.string() == "user:")
        await monitor.poll()
        #expect(captured == ["user:hunter2"])

        // And again, now that the text is one Pastry has written itself.
        await monitor.replace("user:", with: "user")
        #expect(await clipboard.string() == "user")
    }

    /// Copied so recently that the loop has not seen it.
    @Test("leaves something newer alone, and still records it")
    func doesNotReplaceANewerCopy() async {
        let clipboard = FakeClipboard()
        var captured: [String] = []
        let monitor = ClipboardMonitor(source: clipboard) { captured.append($0.text) }
        clipboard.copy("old")
        await monitor.poll()
        clipboard.copy("newer")

        await monitor.replace("old", with: "edited")

        #expect(await clipboard.string() == "newer")
        #expect(captured == ["old", "newer"])
    }

    @Test("reads what was copied before launch, once", arguments: [
        ("old", "edited"), ("something else", "something else"),
    ])
    func replacesAfterALaunch(onClipboard: String, expected: String) async {
        let clipboard = FakeClipboard()
        clipboard.copy(onClipboard)
        let monitor = ClipboardMonitor(source: clipboard) { _ in Issue.record("captured") }

        await monitor.replace("old", with: "edited")
        await monitor.replace("never there", with: "edited")

        #expect(clipboard.readCount == 1)
        #expect(await clipboard.string() == expected)
    }

    @Test("does not read a concealed clip to compare it")
    func doesNotReadConcealedToReplace() async {
        let clipboard = FakeClipboard()
        clipboard.copy("old", types: [ClipboardMonitor.concealedType])
        let monitor = ClipboardMonitor(source: clipboard) { _ in }
        await monitor.replace("old", with: "edited")
        #expect(clipboard.readCount == 0)
    }

    @Test("does not replace a copy that arrives while it reads")
    func doesNotReplaceWhatArrivesMeanwhile() async {
        let clipboard = FakeClipboard()
        clipboard.copy("old")
        let monitor = ClipboardMonitor(source: clipboard) { _ in }
        clipboard.duringRead = { clipboard.copy("old, copied again with more") }
        await monitor.replace("old", with: "edited")
        #expect(await clipboard.string() == "old, copied again with more")
    }
}
