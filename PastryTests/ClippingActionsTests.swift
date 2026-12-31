import Foundation
import Testing
@testable import Pastry

@Suite("ClippingActions")
@MainActor
struct ClippingActionsTests {
    /// Shortcuts can ask while Pastry is still starting.
    @Test("waits for the history to be read")
    func waits() async throws {
        let store = ClipStore()
        let actions = ClippingActions(store: store)
        let early = Task { await actions.clips() }
        let deletion = Task { await actions.delete([Clip.fixture("b").id]) }
        try await Task.sleep(for: .milliseconds(50))
        store.load([.fixture("a"), .fixture("b")])
        actions.historyRestored()
        #expect(await early.value.contains(.fixture("a")))
        await deletion.value
        #expect(store.clips == [.fixture("a")])
        #expect(await actions.clips() == [.fixture("a")])
    }

    @Test("deletes several at once, and only announces a change")
    func deletes() async {
        let store = ClipStore()
        store.load(["a", "b", "c"].map { .fixture($0) })
        var changes = 0
        store.onChange = { changes += 1 }
        let actions = ClippingActions(store: store)
        actions.historyRestored()
        await actions.delete([Clip.fixture("a").id, Clip.fixture("c").id, UUID()])
        #expect(store.clips == [.fixture("b")])
        #expect(changes == 1)
        await actions.delete([UUID()])
        #expect(changes == 1)
    }

    @Test("answers in the order a shortcut has put the clippings in")
    func order() {
        let clips = ["a", "b", "c"].map { Clip.fixture($0) }
        let entities = ClippingQuery.entities(for: [clips[2].id, UUID(), clips[0].id], in: clips)
        #expect(entities.map(\.text) == ["c", "a"])
    }

    @Test("a clipping in Shortcuts has its whole text")
    func entity() {
        let text = String(repeating: "long ", count: 100) + "\nend"
        let entity = ClippingEntity(.fixture(text, app: "Notes", at: 60))
        #expect(entity.id == Clip.fixture(text).id)
        #expect(entity.text == text)
        #expect(entity.app == "Notes")
        #expect(entity.date == Date(timeIntervalSince1970: 60))
    }
}
