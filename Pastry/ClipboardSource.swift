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
    ///
    /// Reads may overlap. `ClipboardMonitor`'s own guards are what make that
    /// safe, so this does not want serialising — and serialising it loses a
    /// clipping behind a stuck read, which `SystemClipboard.reads` explains.
    func string() async -> String?

    /// Replaces the pasteboard contents, returning the resulting change count.
    ///
    /// The count is the point: `ClipboardMonitor.write(_:)` stores it to
    /// suppress Pastry's own clip, so a caller that drops it has a bug. Not
    /// discardable, for that reason.
    func write(_ text: String) -> Int
}

struct SystemClipboard: ClipboardSource {
    /// The one queue pasteboard reads run on.
    ///
    /// Concurrent, not serial. Serial was the first attempt and it was
    /// wrong: a read still waiting on a dead provider would hold up the next
    /// one, and the next one may be a perfectly readable clipping that the
    /// catch-up in `ClipboardMonitor.write(_:)` is about to overwrite. It
    /// would then be lost — the bug this app has spent its whole history
    /// closing, reintroduced to save threads — and every later paste would
    /// cost the user the full catch-up deadline.
    /// `writeDuringASlowReadKeepsTheCopy` is that exact case, and it would
    /// have gone on passing: `FakeClipboard` is not serial, so the test
    /// modelled an ordering the real source no longer allowed.
    ///
    /// Shared by every instance, which with a concurrent queue buys little
    /// over `DispatchQueue.global(qos: .userInitiated)` — the two would
    /// behave the same. The name is the point: a thread stuck inside a
    /// pasteboard read is exactly what someone reading a spindump will be
    /// looking for.
    static let reads = DispatchQueue(
        label: "de.rvdh.Pastry.pasteboard-reads",
        qos: .userInitiated,
        attributes: .concurrent
    )

    private let read: @Sendable () -> String?

    /// - Parameter read: the pasteboard read itself. Injected so a test can
    ///   ask where it ran, which is the whole point of this type; the app
    ///   uses the real one.
    init(
        read: @escaping @Sendable () -> String? = {
            NSPasteboard.general.string(forType: .string)
        }
    ) {
        self.read = read
    }

    var changeCount: Int { NSPasteboard.general.changeCount }

    /// Asks the pasteboard directly rather than listing every type, which would
    /// allocate two throwaway arrays on each of the two polls per second.
    func hasType(_ type: String) -> Bool {
        NSPasteboard.general.availableType(from: [.init(type)]) != nil
    }

    /// On a queue of Pastry's own, not `Task.detached`.
    ///
    /// `NSPasteboard.string(forType:)` is synchronous and cannot be
    /// cancelled, so whatever runs it holds its thread rather than
    /// suspending. On the cooperative pool that is one of about as many
    /// threads as the machine has cores, and losing them stops every piece of
    /// `async` work in the process: the poll loop, the paste, and the
    /// deadline in `ClipboardMonitor.write(_:)` that is meant to rescue the
    /// paste.
    ///
    /// It takes fewer stuck reads to get there than it looks, and they do not
    /// come from where you would guess. The poll loop awaits each poll before
    /// it sleeps, so it never has two reads outstanding — against a provider
    /// that never answers it makes one read and stays inside it for ever,
    /// never reaching the sleep. The reads that accumulate come from
    /// elsewhere: one per paste, from the catch-up in `write(_:)`, and one
    /// per display sleep and wake, which cancels the loop's task without
    /// cancelling the read it was inside. So the pool goes after roughly as
    /// many pastes or wakes as the machine has cores — not after any amount
    /// of waiting.
    ///
    /// What this does not do is bound the pile-up. A read cannot be
    /// cancelled, so one nobody wants any more still has to finish; here that
    /// costs GCD worker threads, which are more plentiful, and leaves the
    /// cooperative pool the rest of the app's `async` work runs on untouched.
    /// What keeps the user's paste clear of it is the deadline in
    /// `ClipboardMonitor.write(_:)`.
    func string() async -> String? {
        let read = self.read
        return await withCheckedContinuation { continuation in
            Self.reads.async {
                var text = read()
                // Anything beyond ASCII arrives as UTF-16 inside, and every
                // comparison and every save would convert it again, on the
                // main actor. Once, here, is enough.
                text?.makeContiguousUTF8()
                continuation.resume(returning: text)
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
