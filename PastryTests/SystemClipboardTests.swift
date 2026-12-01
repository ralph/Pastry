import AppKit
import Testing
@testable import Pastry

/// The real wrapper, which `ClipboardSource` exists to keep out of the rest of
/// the tests. Where its read runs is the whole point of the type, though, and
/// only the real one can be asked — the same reason `SystemScreenSleep` has a
/// suite of its own.
@Suite("SystemClipboard")
@MainActor
struct SystemClipboardTests {
    /// `NSPasteboard.string(forType:)` is synchronous and cannot be
    /// cancelled, so whatever runs it holds its thread rather than suspending.
    /// On the cooperative pool that is one of about as many threads as the
    /// machine has cores, and losing them stops every piece of `async` work in
    /// the process.
    ///
    /// The read reports where it ended up, through a queue specific — visible
    /// to whatever runs on that queue and to nothing else — and brings the
    /// answer back as its result. So there is no timing in this, no suspended
    /// queue to resume, and no reading of the real pasteboard: an earlier
    /// version had all three, and could pass against the regression it exists
    /// to catch whenever the main actor was busy, which on CI it is.
    @Test("runs the read on Pastry's own queue, not the cooperative pool")
    func readsOnPastrysQueue() async {
        let onPastrysQueue = DispatchSpecificKey<Bool>()
        SystemClipboard.reads.setSpecific(key: onPastrysQueue, value: true)

        let clipboard = SystemClipboard {
            DispatchQueue.getSpecific(key: onPastrysQueue) == true
                ? "on Pastry's queue"
                : "somewhere else"
        }

        #expect(await clipboard.string() == "on Pastry's queue")
    }
}
