/// Waits for a task, but no longer than `limit`. The task itself goes on.
///
/// The limit is "that long, plus however long the main actor stays busy"
/// rather than a hard bound.
///
/// A stream rather than a continuation: both arms can finish, and resuming a
/// continuation twice is a crash, while a second yield to a stream nobody is
/// reading is dropped. It leans on `makeStream`'s default unbounded
/// buffering, because both arms can yield before the loop starts iterating
/// and only unbounded buffering promises the first yield survives. A
/// `bufferingPolicy` that dropped it would hang the caller for ever — a
/// pasteboard read that never answers, reintroduced by a tidy-up.
///
/// Not a task group either: a group awaits its children on the way out, and
/// the work is exactly the child that may not come back.
///
/// - Returns: what the task returned, or nil if it took too long.
@MainActor
@discardableResult
func wait<Value: Sendable>(for work: Task<Value, Never>, atMost limit: Duration) async -> Value? {
    let (finished, report) = AsyncStream<Value?>.makeStream()
    Task { report.yield(await work.value) }
    let timer = Task {
        try? await Task.sleep(for: limit)
        report.yield(nil)
    }
    var result: Value?
    for await value in finished {
        result = value
        break
    }
    // Otherwise every paste leaves a task sleeping out the rest of the limit.
    timer.cancel()
    report.finish()
    return result
}
