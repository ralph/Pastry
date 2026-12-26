import Foundation
import Testing
@testable import Pastry

@Suite("HistoryModel")
@MainActor
struct HistoryModelTests {
    private let store = ClipStore()
    private let model: HistoryModel

    /// Newest first, as the window lists them.
    private init(clips: [Clip]) {
        model = HistoryModel(store: store)
        store.load(clips)
        store.onChange = { [model] in model.historyChanged() }
        model.selectNewest()
    }

    init() { self.init(clips: ["a", "b", "c", "d"].map { Clip.fixture($0) }) }

    private func select(_ text: String) { model.select(Clip.fixture(text).id) }
    private var shown: String? { model.shownClip?.text }
    private var listed: [String] { model.clips.map(\.text) }

    private func search(_ query: String) async {
        model.query = query
        await model.searching?.value
    }

    // MARK: - Selection

    @Test("opening selects the newest clipping")
    func opensOnTheNewest() async {
        #expect(shown == "a")
        select("c")
        await search("c")
        model.selectNewest()
        #expect(shown == "a")
        #expect(model.query.isEmpty)
        #expect(listed == ["a", "b", "c", "d"])
    }

    @Test("a new copy does not move the selection")
    func newCopyLeavesTheSelection() {
        select("b")
        store.add(Clip.fixture("new"))
        #expect(shown == "b")
        store.add(Clip.fixture("b", app: "Terminal", at: 9))
        #expect(shown == "b")
        #expect(listed == ["b", "new", "a", "c", "d"])
    }

    @Test("the first clipping of an empty history is selected")
    func selectsTheFirstEver() {
        store.clear()
        #expect(model.shownClip == nil)
        store.add(Clip.fixture("first"))
        #expect(shown == "first")
    }

    @Test("deleting selects the next one down, or the one above the last")
    func deletingMovesOn() {
        select("c")
        model.delete()
        #expect(shown == "d")
        model.delete()
        #expect(shown == "b")
        model.delete()
        model.delete()
        #expect(model.shownClip == nil)
        model.delete()
        #expect(store.count == 0)
    }

    /// The bezel can delete too, and lowering Remember takes several at once.
    @Test("a selected clipping that goes away elsewhere is replaced by a neighbour")
    func selectionSurvivesOtherDeletions() {
        select("c")
        store.remove(Clip.fixture("c"))
        #expect(shown == "d")
        store.rememberCount = 1
        #expect(shown == "a")
    }

    // MARK: - Search

    @Test("every word has to be in the text or the application's name", arguments: [
        ("curl", ["curl -v", "Curling"]),
        ("terminal curl", ["curl -v"]),
        ("CURL  Terminal ", ["curl -v"]),
        ("uber", ["Über uns"]),
        ("safari", ["Curling", "Über uns"]),
        ("curl uns", []),
        ("   ", ["curl -v", "Curling", "Über uns", "ls"]),
    ])
    func searches(query: String, expected: [String]) async {
        let tests = Self(clips: [
            Clip.fixture("curl -v", app: "Terminal"), Clip.fixture("Curling", app: "Safari"),
            Clip.fixture("Über uns", app: "Safari"),
            Clip(id: Clip.fixture("ls").id, text: "ls", source: nil, date: .now),
        ])
        await tests.search(query)
        #expect(tests.listed == expected)
    }

    @Test("the first result is selected when the selected clipping is not one")
    func searchSelectsTheFirstResult() async {
        let tests = Self(clips: ["x1", "y", "x2", "x3"].map { Clip.fixture($0) })
        tests.select("x2")
        await tests.search("x")
        #expect(tests.shown == "x2", "it is among the results")
        await tests.search("1")
        #expect(tests.shown == "x1")
        await tests.search("nothing like it")
        #expect(tests.model.shownClip == nil)
        #expect(!tests.model.isHistoryEmpty)
        await tests.search("")
        #expect(tests.shown == "x1")
    }

    @Test("a search typed past does not show its results")
    func onlyTheLastSearchCounts() async {
        model.query = "a"
        let first = model.searching
        model.query = "b"
        await first?.value
        await model.searching?.value
        #expect(listed == ["b"])
    }

    @Test("a copy made while the first search is running is found")
    func copyDuringTheFirstSearch() async {
        model.query = "b"
        await Task.yield()
        store.add(Clip.fixture("bb"))
        await model.searching?.value
        #expect(listed == ["bb", "b"])
    }

    @Test("a new copy joins the results if it matches")
    func resultsFollowTheHistory() async {
        await search("b")
        store.add(Clip.fixture("bb"))
        store.add(Clip.fixture("no"))
        await model.searching?.value
        #expect(listed == ["bb", "b"])
        #expect(shown == "b")
    }

    // MARK: - Actions

    @Test("puts the selected clipping on the clipboard, and nothing while editing")
    func putsOnClipboard() {
        var put: [String] = []
        model.onPutOnClipboard = { put.append($0.text) }
        select("c")
        model.putOnClipboard()
        model.edit()
        model.putOnClipboard()
        model.delete()
        #expect(put == ["c"])
        #expect(store.count == 4)
    }

    @Test("knows when putting it on the clipboard would change nothing")
    func alreadyOnClipboard() {
        // Not known, as for what was copied before launch.
        #expect(!model.isAlreadyOnClipboard)
        model.clipboardText = "a"
        #expect(model.isAlreadyOnClipboard)

        // The first one, but an image or a password has been copied since.
        model.clipboardText = nil
        #expect(!model.isAlreadyOnClipboard)

        // On the clipboard, but it would still move to the top.
        select("b")
        model.clipboardText = "b"
        #expect(!model.isAlreadyOnClipboard)
    }

    // MARK: - Editing

    @Test("saving changes the clipping where it is and reports both texts")
    func savesADraft() {
        var edited: [[String]] = []
        model.onEdited = { edited.append([$0, $1]) }
        select("b")
        model.edit()
        #expect(model.draft == "b")
        model.draftChanged(to: "b without the password")
        model.save()

        #expect(model.draft == nil)
        #expect(listed == ["a", "b without the password", "c", "d"])
        #expect(shown == "b without the password")
        #expect(edited == [["b", "b without the password"]])
    }

    @Test("saving without a change reports nothing")
    func savesNothing() {
        var changes = 0
        model.onEdited = { _, _ in changes += 1 }
        model.edit()
        model.save()
        #expect(changes == 0)
        #expect(model.draft == nil)
    }

    @Test("a blank draft cannot be saved")
    func refusesBlank() {
        model.edit()
        model.draftChanged(to: " \n ")
        #expect(!model.canSave)
        model.save()
        #expect(model.draft != nil)
        #expect(listed.first == "a")
    }

    @Test("cancelling drops the changes")
    func cancels() {
        model.edit()
        model.draftChanged(to: "changed")
        model.cancelEditing()
        #expect(shown == "a")
        #expect(store.clips.first?.text == "a")
    }

    /// Copying goes on while someone types.
    @Test("a draft survives its clipping leaving the history")
    func draftOutlivesItsClip() {
        select("d")
        model.edit()
        model.draftChanged(to: "kept")
        store.rememberCount = 2
        #expect(shown == "d")
        model.save()
        #expect(listed == ["kept", "a"])
        #expect(shown == "kept")
    }

    @Test("leaving an unchanged draft asks nothing")
    func leavesQuietly() {
        model.askAboutDraft = { Issue.record("asked"); return .stay }
        model.edit()
        #expect(model.finishEditing())
        #expect(model.draft == nil)
        #expect(model.finishEditing(), "and there is nothing to leave now")
    }

    @Test("selecting another clipping asks about a changed draft", arguments: [
        (HistoryModel.LeavingDraft.save, "b", ["changed", "b", "c", "d"]),
        (.discard, "b", ["a", "b", "c", "d"]),
        (.stay, "a", ["a", "b", "c", "d"]),
    ])
    func asksBeforeLeaving(answer: HistoryModel.LeavingDraft, shown: String, listed: [String]) async {
        var offers: [Bool] = []
        model.askAboutDraft = { [model] in offers.append(model.canSave); return answer }
        model.edit()
        model.draftChanged(to: "changed")
        // Two at once, as a held arrow key sends them: still one question.
        select("c")
        select("b")
        await until { !model.isLeaving }

        #expect(offers == [true])
        #expect(self.shown == shown)
        #expect(self.listed == listed)
        #expect((model.draft != nil) == (answer == .stay))
        #expect(model.selection == Clip.fixture(shown).id)
    }

    @Test("a blank draft can only be discarded or gone back to")
    func offersNoSavingOfBlank() {
        var offers: [Bool] = []
        model.askAboutDraft = { [model] in offers.append(model.canSave); return .discard }
        model.edit()
        model.draftChanged(to: "")
        #expect(model.finishEditing())
        #expect(offers == [false])
    }
}
