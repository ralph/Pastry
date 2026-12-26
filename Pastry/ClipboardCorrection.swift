/// Brings the clipboard in line with a clipping that was edited, if it still
/// holds the text the clipping had before.
///
/// Here rather than in `AppDelegate` so that the order can be tested: two
/// quick edits have to arrive one after the other, or the second finds the
/// text before the first one and does nothing.
@MainActor
final class ClipboardCorrection {
    /// The latest correction, done or not. Quitting waits for it.
    private(set) var latest: Task<Void, Never>?

    private let paster: Paster
    private let monitor: ClipboardMonitor

    init(paster: Paster, monitor: ClipboardMonitor) {
        self.paster = paster
        self.monitor = monitor
    }

    func replace(_ old: String, with new: String) {
        monitor.expectReplacing(old)
        latest = Task { [previous = latest, paster, monitor] in
            await previous?.value
            // A clipping about to be typed stays what it is.
            await paster.waitUntilIdle()
            await monitor.replace(old, with: new)
        }
    }
}
