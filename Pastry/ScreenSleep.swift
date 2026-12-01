import AppKit
import CoreGraphics

/// When the displays go dark, and when they come back.
///
/// Behind a protocol for the reason `ClipboardSource` is: the real one can
/// only be driven by the system — nothing outside it can post to NSWorkspace's
/// notification centre — and the thing that depends on it, `ClipboardMonitor`,
/// is a file about polling rules that has no other business with AppKit.
///
/// `screensDidSleep` rather than `willSleep`: a machine can sit awake with its
/// display off for hours, and that is the stretch worth catching. It also
/// means a laptop in clamshell mode driving an external display never pauses,
/// because its screens have not slept.
@MainActor
protocol ScreenSleep {
    /// Whether the displays are dark right now.
    ///
    /// Watching only ever reports the next change, so something started while
    /// they are already dark has no notification coming and has to ask.
    var areAsleep: Bool { get }

    /// Starts reporting, replacing anything already being reported to.
    func watch(
        onSleep: @escaping @Sendable @MainActor () -> Void,
        onWake: @escaping @Sendable @MainActor () -> Void
    )

    /// Stops reporting. Idempotent.
    func stopWatching()
}

@MainActor
final class SystemScreenSleep: ScreenSleep {
    private let center: NotificationCenter
    private var observers: [any NSObjectProtocol] = []

    init(center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.center = center
    }

    /// The main display answers for all of them, the same way
    /// `screensDidSleep` does: it is posted when the screens go dark, not per
    /// screen, so a second display awake means the main one is too.
    var areAsleep: Bool { CGDisplayIsAsleep(CGMainDisplayID()) != 0 }

    func watch(
        onSleep: @escaping @Sendable @MainActor () -> Void,
        onWake: @escaping @Sendable @MainActor () -> Void
    ) {
        stopWatching()
        observers = [
            observe(NSWorkspace.screensDidSleepNotification, onSleep),
            observe(NSWorkspace.screensDidWakeNotification, onWake),
        ]
    }

    func stopWatching() {
        for observer in observers { center.removeObserver(observer) }
        observers = []
    }

    private func observe(
        _ name: Notification.Name,
        _ act: @escaping @Sendable @MainActor () -> Void
    ) -> any NSObjectProtocol {
        // No queue, so this runs where it is posted — the main thread, which
        // is where NSWorkspace posts these. An `OperationQueue.main` observer
        // would arrive a turn of the run loop later.
        center.addObserver(forName: name, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated(act)
        }
    }
}
