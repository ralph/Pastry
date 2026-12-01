import AppKit
import Testing
@testable import Pastry

/// The real wrapper, which `ClipboardSource` exists to keep out of the rest of
/// the tests. Where its read runs is the whole point of the type, though, and
/// only the real one can be asked about that — the same reason
/// `SystemScreenSleep` has a suite of its own.
@Suite("SystemClipboard")
@MainActor
struct SystemClipboardTests {
    /// `NSPasteboard.string(forType:)` is synchronous and cannot be
    /// cancelled, so whatever runs it holds its thread rather than suspending.
    /// On the cooperative pool that is one of as many threads as the machine
    /// has cores, and the poll loop starts another read every interval — so a
    /// provider that never answers takes the whole process down with it.
    ///
    /// Pinned by holding the queue: a suspended queue must hold the read up,
    /// which a read on the pool would sail straight past. The wait is a plain
    /// sleep rather than a poll for a condition, because what is being waited
    /// for is the *absence* of a result.
    ///
    /// This reads the real pasteboard. Reading does not change it, and the
    /// text is neither inspected nor logged.
    @Test("dispatches the read to its own queue, not the cooperative pool")
    func readsOnItsOwnQueue() async {
        let queue = DispatchQueue(label: "PastryTests.pasteboard-reads")
        queue.suspend()
        let clipboard = SystemClipboard(reads: queue)
        var finished = false

        let read = Task { _ = await clipboard.string(); finished = true }
        try? await Task.sleep(for: .milliseconds(200))

        #expect(!finished, "the read came back while its queue was held")

        // Let it go, so nothing is left suspended. Bounded rather than
        // awaited: this reads the real pasteboard, and an application that
        // never answered would otherwise hang the run instead of failing it.
        queue.resume()
        await until({ finished }, within: .seconds(5))
        #expect(finished, "the read never came back once the queue was let go")
        _ = await read.value
    }

    /// One queue for every instance, so "one pasteboard read at a time" holds
    /// for the process and a stuck read cannot be joined by another every
    /// half second. Identity is the whole assertion: a computed property
    /// handing out a fresh queue each time would read the same and serialise
    /// nothing.
    @Test("shares one queue across instances")
    func sharesOneQueue() {
        #expect(SystemClipboard.sharedReads === SystemClipboard.sharedReads)
    }
}
