import AppKit
import Testing
@testable import Pastry

/// The one place AppKit belongs in these tests: `ClipboardMonitor` is driven
/// through a fake, so this is what pins the real notification names to the
/// sleeping and waking the monitor is told about.
///
/// Two things here no test can cover, both for the same reason — the system
/// is the only thing that can produce them. One is the default centre being
/// NSWorkspace's own, since nothing outside the system can post to it. The
/// other is `areAsleep`, which reads the live display state: asserting it
/// while the tests run would only assert that the machine running them has a
/// lit screen, which is not true of every machine that runs them. Both are
/// proved by a display actually going dark, and nowhere else.
@Suite("SystemScreenSleep")
@MainActor
struct SystemScreenSleepTests {
    private func makeScreens() -> (NotificationCenter, SystemScreenSleep) {
        let center = NotificationCenter()
        return (center, SystemScreenSleep(center: center))
    }

    @Test("reports the displays sleeping, and waking")
    func reportsBoth() {
        let (center, screens) = makeScreens()
        var reported: [String] = []
        screens.watch(onSleep: { reported.append("sleep") }, onWake: { reported.append("wake") })
        defer { screens.stopWatching() }

        center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)

        #expect(reported == ["sleep", "wake"])
    }

    /// The two are not interchangeable, and a swap would leave the monitor
    /// pausing when it should resume — which every test that drives it through
    /// a fake would go on passing.
    @Test("does not confuse the two")
    func doesNotSwapThem() {
        let (center, screens) = makeScreens()
        var reported: [String] = []
        screens.watch(onSleep: { reported.append("sleep") }, onWake: { reported.append("wake") })
        defer { screens.stopWatching() }

        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)

        #expect(reported == ["wake"])
    }

    @Test("reports nothing once it has stopped")
    func stopsReporting() {
        let (center, screens) = makeScreens()
        var reported = 0
        screens.watch(onSleep: { reported += 1 }, onWake: { reported += 1 })

        screens.stopWatching()
        center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        center.post(name: NSWorkspace.screensDidWakeNotification, object: nil)

        #expect(reported == 0)
    }

    /// Watching twice must not leave the first watch running: the monitor
    /// re-watches on every `start()`, so a stale one would report to a closure
    /// nobody owns any more.
    @Test("a second watch replaces the first")
    func watchingAgainReplaces() {
        let (center, screens) = makeScreens()
        var first = 0
        var second = 0
        screens.watch(onSleep: { first += 1 }, onWake: {})
        screens.watch(onSleep: { second += 1 }, onWake: {})
        defer { screens.stopWatching() }

        center.post(name: NSWorkspace.screensDidSleepNotification, object: nil)

        #expect(first == 0)
        #expect(second == 1)
    }
}
