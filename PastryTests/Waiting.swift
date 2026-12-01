import Foundation

/// Waits for something another task will do, rather than sleeping for a
/// guessed interval and hoping. Returns as soon as it is true.
///
/// Bounded so that code which never satisfies the condition fails the test
/// it is in rather than hanging the whole run.
///
/// Shared because several suites now drive work that finishes on a task of
/// its own: a poll loop, a paste, a merge.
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
