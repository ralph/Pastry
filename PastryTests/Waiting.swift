import AppKit

/// Waits for something another task will do, rather than sleeping for a
/// guessed interval and hoping. Returns as soon as it is true, and is
/// bounded so that code which never satisfies it fails this test rather
/// than hanging the run.
@MainActor
@discardableResult
func until(_ condition: () -> Bool, within limit: Duration = .seconds(2)) async -> Bool {
    let deadline = ContinuousClock.now.advanced(by: limit)
    while !condition() {
        guard ContinuousClock.now < deadline else { return false }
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
