import Foundation
import Testing
@testable import Pastry

@Suite("AllClippings")
@MainActor
struct AllClippingsTests {
    @Test("joins every clipping, in the order it was copied, one per line")
    func joinsInCopyOrder() {
        let store = ClipStore()
        store.add(Clip.fixture("first", at: 1))
        store.add(Clip.fixture("two\nlines", at: 2))
        store.add(Clip.fixture("last", at: 3))
        #expect(AllClippings.text(of: store.clips) == "first\ntwo\nlines\nlast")
    }

    /// Choosing a clipping moves it to the top without making it newer, so
    /// the history's order is not the order things were copied in.
    @Test("puts a clipping chosen since by when it was copied, not where it now sits")
    func ignoresAMoveToTheTop() {
        let store = ClipStore()
        store.add(Clip.fixture("a", at: 1))
        store.add(Clip.fixture("b", at: 2))
        store.moveToTop(Clip.fixture("a", at: 1))
        #expect(store.clips.map(\.text) == ["a", "b"])

        #expect(AllClippings.text(of: store.clips) == "a\nb")
    }

    @Test("keeps the history's order, oldest first, for clippings copied at the same moment")
    func sameDateKeepsHistoryOrder() {
        let clips = ["newest", "middle", "oldest"].map { Clip.fixture($0) }
        #expect(AllClippings.text(of: clips) == "oldest\nmiddle\nnewest")
    }

    @Test("pastes the whole history, not the rows a menu would show, and leaves it as it was")
    func pastesEverythingAndKeepsTheHistory() async {
        let store = ClipStore()
        for (index, text) in ["one", "two", "three"].enumerated() {
            store.add(Clip.fixture(text, at: TimeInterval(index)))
        }
        let before = store.clips
        let recorder = Paster.Recorder()

        let outcome = await AllClippings.paste(
            from: store, with: Paster.fixture(recorder: recorder), into: nil
        )

        #expect(outcome == .pasted)
        #expect(recorder.written == ["one\ntwo\nthree"])
        #expect(store.clips == before)
    }

    @Test("writes the joined text to the file as UTF-8")
    func writesUTF8() async throws {
        let url = URL.temporaryDirectory.appending(path: "AllClippingsTests-\(UUID().uuidString).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        let clips = [Clip.fixture("🥐", at: 2), Clip.fixture("Grüße", at: 1)]

        try await AllClippings.write(clips, to: url)

        #expect(try Data(contentsOf: url) == Data("Grüße\n🥐".utf8))
    }
}
