import AppKit

/// The parts of a pasteboard the monitor needs.
///
/// A protocol so the polling rules can be tested against a fake; the real
/// implementation is a thin wrapper over `NSPasteboard.general`. Type names are
/// plain strings to keep the protocol, and its fake, free of AppKit.
///
/// Writing is part of this protocol on purpose. Pastry must not re-record the
/// clip it just pasted, and the only way to suppress that without a race is for
/// the write itself to report the change count it produced — see
/// `ClipboardMonitor.write(_:)`.
@MainActor
protocol ClipboardSource {
    var changeCount: Int { get }
    func hasType(_ type: String) -> Bool

    /// Reads the pasteboard's plain text, off the main actor.
    ///
    /// The owning application supplies the data when it is asked for, and it
    /// may be slow to do so — a large copy from Remote Desktop, or a clip
    /// arriving from an iPhone over Universal Clipboard, can take seconds.
    /// Reading that on the main actor would freeze the menu bar for the
    /// duration, so the read happens elsewhere and only the result comes back.
    func string() async -> String?

    /// Replaces the pasteboard contents, returning the resulting change count.
    ///
    /// The count is the point: `ClipboardMonitor.write(_:)` stores it to
    /// suppress Pastry's own clip, so a caller that drops it has a bug. Not
    /// discardable, for that reason.
    func write(_ text: String) -> Int
}

struct SystemClipboard: ClipboardSource {
    /// Where the read runs. One queue for every instance by default, so
    /// there is one place in the process where pasteboard reads happen.
    ///
    /// Concurrent, not serial. Serial was the first attempt and it was
    /// wrong: a read still waiting on a dead provider would hold up the next
    /// one, and the next one may be a perfectly readable clipping that the
    /// catch-up in `ClipboardMonitor.write(_:)` is about to overwrite. It
    /// would then be lost — which is the bug this app has spent its whole
    /// history closing, reintroduced to save threads.
    /// `writeDuringASlowReadKeepsTheCopy` is that exact case, and it would
    /// have gone on passing: `FakeClipboard` is not serial, so the test
    /// would have modelled an ordering the real source no longer allowed.
    static let sharedReads = DispatchQueue(
        label: "de.rvdh.Pastry.pasteboard-reads",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private let reads: DispatchQueue

    /// - Parameter reads: the queue the read is dispatched to. Injected for
    ///   the test that pins it there; the app uses the shared one.
    init(reads: DispatchQueue = SystemClipboard.sharedReads) {
        self.reads = reads
    }

    var changeCount: Int { NSPasteboard.general.changeCount }

    /// Asks the pasteboard directly rather than listing every type, which would
    /// allocate two throwaway arrays on each of the two polls per second.
    func hasType(_ type: String) -> Bool {
        NSPasteboard.general.availableType(from: [.init(type)]) != nil
    }

    /// On a queue of its own, not `Task.detached`.
    ///
    /// `NSPasteboard.string(forType:)` is synchronous and cannot be
    /// cancelled, so a task running it holds its thread rather than
    /// suspending. On the cooperative pool that is one of as many threads as
    /// the machine has cores — and the poll loop starts another read every
    /// interval for as long as there is a change it has not consumed. Against
    /// an application that never answers, the pool is gone within seconds,
    /// and then nothing in the process that needs it runs: the poll loop, the
    /// debounced save, the paste, and the deadline in
    /// `ClipboardMonitor.write(_:)` that is supposed to rescue the paste.
    ///
    /// What this does not do is bound the pile-up. A read cannot be
    /// cancelled, so one that nobody wants any more still has to finish, and
    /// against a provider that never answers the loop adds another every
    /// interval. On the cooperative pool that killed the process within
    /// seconds; here it costs GCD threads, which are far more plentiful and
    /// whose exhaustion stops further reads rather than everything else.
    /// What keeps the user's paste out of it is the deadline in
    /// `ClipboardMonitor.write(_:)`.
    ///
    /// Not cancellable, as before — awaiting a detached task's value was not
    /// either. A read nobody wants any more finishes into nothing.
    func string() async -> String? {
        await withCheckedContinuation { continuation in
            reads.async {
                continuation.resume(returning: NSPasteboard.general.string(forType: .string))
            }
        }
    }

    func write(_ text: String) -> Int {
        let pasteboard = NSPasteboard.general
        let changeCount = pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        // clearContents() reports the count its own change produced; setString
        // does not bump it again, so this identifies the write exactly.
        return changeCount
    }
}
