import Foundation

/// Waits for something another task will do, rather than sleeping for a
/// guessed interval and hoping. Returns as soon as it is true, and is bounded
/// so that code which never satisfies it fails the test rather than hanging
/// the run.
///
/// Shared because more than one suite needs it, which is the threshold
/// `PreferencesFixtures` states. It was private to `ClipboardMonitorTests`
/// until `SystemClipboardTests` arrived, and briefly lived here before that —
/// it went back when it turned out only one suite used it.
@MainActor
func until(
    _ condition: () -> Bool,
    within limit: Duration = .seconds(2)
) async {
    let deadline = ContinuousClock.now.advanced(by: limit)
    while !condition(), ContinuousClock.now < deadline {
        try? await Task.sleep(for: .milliseconds(5))
    }
}
