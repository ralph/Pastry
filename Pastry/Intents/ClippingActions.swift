import Foundation

/// The history of the running app, for actions in Shortcuts.
///
/// macOS can start Pastry just to run one, and nothing says that it waits for
/// the launch to be over. So everything here waits until the history has been
/// read: before that it looks empty.
@MainActor
final class ClippingActions {
    private let store: ClipStore
    private var isRestored = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    init(store: ClipStore) {
        self.store = store
    }

    func historyRestored() {
        isRestored = true
        waiting.forEach { $0.resume() }
        waiting = []
    }

    /// Newest first.
    func clips() async -> [Clip] {
        await restored()
        return store.clips
    }

    /// Clips that have left the history in the meantime are no error.
    func delete(_ ids: Set<Clip.ID>) async {
        await restored()
        store.remove(ids)
    }

    private func restored() async {
        guard !isRestored else { return }
        await withCheckedContinuation { waiting.append($0) }
    }
}
