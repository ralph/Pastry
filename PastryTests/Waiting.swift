import AppKit

/// Waits for something another task will do, rather than sleeping for a
/// guessed interval and hoping. Returns as soon as it is true, and is
/// bounded so that code which never satisfies it fails this test rather
/// than hanging the run.
///
/// Bounded by the clock and by the number of looks. All tests share one main
/// actor, and on CI it can be busy for longer than the whole limit; the code
/// waited for has then had no turn yet, and neither has this.
@MainActor
@discardableResult
func until(_ condition: () -> Bool, within limit: Duration = .seconds(2)) async -> Bool {
    let deadline = ContinuousClock.now.advanced(by: limit)
    var looks = 0
    while !condition() {
        guard ContinuousClock.now < deadline || looks < 50 else { return false }
        looks += 1
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

extension NSView {
    func firstView<T: NSView>(_ type: T.Type, where matches: (T) -> Bool = { _ in true }) -> T? {
        if let found = self as? T, matches(found) { return found }
        for view in subviews {
            if let found = view.firstView(type, where: matches) { return found }
        }
        return nil
    }
}
