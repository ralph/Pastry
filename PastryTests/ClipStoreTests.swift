import Foundation
import Testing
@testable import Pastry

@Suite("ClipStore")
@MainActor
struct ClipStoreTests {
    @Test("starts empty")
    func startsEmpty() {
        #expect(ClipStore().count == 0)
    }

    @Test("inserts new clips at the front")
    func newestFirst() {
        let store = ClipStore()
        store.add(Clip.fixture("first"))
        store.add(Clip.fixture("second"))
        #expect(store.clips.map(\.text) == ["second", "first"])
    }

    @Test("moves a duplicate to the front instead of adding a second copy")
    func duplicateMovesToFront() {
        let store = ClipStore()
        store.add(Clip.fixture("a"))
        store.add(Clip.fixture("b"))
        store.add(Clip.fixture("a"))
        #expect(store.clips.map(\.text) == ["a", "b"])
        #expect(store.count == 2)
    }

    @Test("a duplicate carries the newer app and date")
    func duplicateTakesNewerMetadata() {
        let store = ClipStore()
        store.add(Clip.fixture("a", app: "Safari", at: 100))
        store.add(Clip.fixture("a", app: "Terminal", at: 200))
        #expect(store.clips.first?.appName == "Terminal")
        #expect(store.clips.first?.date == Date(timeIntervalSince1970: 200))
    }

    /// The window shows a clip by its identity. Copying the same text again
    /// must not make the one on screen disappear.
    @Test("a duplicate stays the same clip")
    func duplicateKeepsItsIdentity() {
        let store = ClipStore()
        let first = Clip.fixture("a", id: UUID())
        store.add(first)
        store.add(Clip.fixture("a", id: UUID()))
        #expect(store.clips.map(\.id) == [first.id])
    }

    @Test("editing keeps a clip's place, identity, app and date")
    func replaceTextKeepsEverythingElse() {
        let store = ClipStore()
        let secret = Clip.fixture("user:secret", app: "Terminal", at: 100)
        store.add(Clip.fixture("oldest"))
        store.add(secret)
        store.add(Clip.fixture("newest"))

        store.replaceText(of: secret, with: "user:")

        #expect(store.clips.map(\.text) == ["newest", "user:", "oldest"])
        #expect(store.clips[1] == Clip.fixture("user:", app: "Terminal", at: 100, id: secret.id))
    }

    /// An edit can take longer than the clip stays as it was: copying its old
    /// text again in the meantime gives it a newer app and date.
    @Test("editing keeps the stored clip's app and date, not the caller's copy")
    func replaceTextPrefersTheStoredClip() {
        let store = ClipStore()
        store.add(Clip.fixture("shared", app: "Safari", at: 200))
        store.replaceText(of: Clip.fixture("shared", app: "Stale", at: 1), with: "edited")
        #expect(store.clips.first?.appName == "Safari")
        #expect(store.clips.first?.date == Date(timeIntervalSince1970: 200))
    }

    /// The bezel or the window may hold a copy from before an edit. It still
    /// means the same clip, and never another one that happens to have the
    /// text it had then.
    @Test("a clip is found by its identity, not by its text")
    func identityOutlivesTheText() {
        let store = ClipStore()
        let before = Clip.fixture("before", id: UUID())
        store.add(before)
        store.replaceText(of: before, with: "after")
        store.add(Clip.fixture("before", id: UUID()))

        #expect(store.firstIndex(of: before) == 1)
        store.moveToTop(before)
        #expect(store.clips.map(\.text) == ["after", "before"])
        store.remove(before)
        #expect(store.clips.map(\.text) == ["before"])
        store.remove(before)
        #expect(store.count == 1)
    }

    /// Equal to Swift, but not the same thing to paste.
    @Test("an edit that changes only how an accent is written counts")
    func replaceTextSeesNormalization() {
        let store = ClipStore()
        store.add(Clip.fixture("e\u{301}"))
        store.replaceText(of: Clip.fixture("e\u{301}"), with: "\u{e9}")
        #expect(store.clips.map { Array($0.text.utf8) } == [[0xC3, 0xA9]])
    }

    @Test("editing a clip into another one's text leaves one of them")
    func replaceTextMergesDuplicates() {
        let store = ClipStore()
        store.add(Clip.fixture("edited"))
        store.add(Clip.fixture("between"))
        store.add(Clip.fixture("same"))

        store.replaceText(of: Clip.fixture("edited"), with: "same")

        #expect(store.clips.map(\.text) == ["between", "same"])
        #expect(store.clips.last?.id == Clip.fixture("edited").id)
    }

    @Test("an edited clip that has left the history comes back at the top")
    func replaceTextBringsBackAClip() {
        let store = ClipStore(rememberCount: 2)
        let edited = Clip.fixture("edited", app: "Terminal", at: 1)
        for clip in [edited, Clip.fixture("2"), Clip.fixture("3")] { store.add(clip) }

        store.replaceText(of: edited, with: "worth keeping")

        #expect(store.clips.map(\.text) == ["worth keeping", "3"])
        #expect(store.clips.first?.appName == "Terminal")
    }

    @Test("never stores empty text")
    func ignoresEmptyText() {
        let store = ClipStore()
        store.add(Clip.fixture(""))
        #expect(store.count == 0)
    }

    /// A whitespace-only clip has an empty display text, so it would take a
    /// history slot and draw a blank menu row.
    @Test("never stores whitespace-only text")
    func ignoresWhitespaceOnlyText() {
        let store = ClipStore()
        store.add(Clip.fixture("   \n\t  "))
        #expect(store.count == 0)
    }

    @Test("drops the oldest clip once full")
    func capsAtRememberCount() {
        let store = ClipStore(rememberCount: 3)
        for text in ["1", "2", "3", "4"] { store.add(Clip.fixture(text)) }
        #expect(store.clips.map(\.text) == ["4", "3", "2"])
    }

    @Test("trims immediately when the remember count is lowered")
    func loweringRememberCountTrims() {
        let store = ClipStore(rememberCount: 5)
        for text in ["1", "2", "3", "4", "5"] { store.add(Clip.fixture(text)) }
        store.rememberCount = 2
        #expect(store.clips.map(\.text) == ["5", "4"])
    }

    /// A negative count made trim() remove more clips than the list held,
    /// which traps. Feature 8 binds this to a Preferences control.
    @Test("survives a negative remember count instead of trapping")
    func negativeRememberCountIsClamped() {
        let store = ClipStore()
        for text in ["1", "2", "3"] { store.add(Clip.fixture(text)) }
        store.rememberCount = -1
        #expect(store.rememberCount == 0)
        #expect(store.count == 0)
    }

    @Test("clamps a negative remember count passed to the initialiser")
    func negativeRememberCountInInitIsClamped() {
        #expect(ClipStore(rememberCount: -5).rememberCount == 0)
    }

    @Test("a remember count of zero keeps nothing")
    func zeroRememberCountKeepsNothing() {
        let store = ClipStore(rememberCount: 0)
        store.add(Clip.fixture("vanishes"))
        #expect(store.count == 0)
    }

    @Test("reads a clip by index and returns nil out of range")
    func clipAtIndex() {
        let store = ClipStore()
        store.add(Clip.fixture("only"))
        #expect(store.clip(at: 0)?.text == "only")
        #expect(store.clip(at: 1) == nil)
        #expect(store.clip(at: -1) == nil)
    }

    @Test("removes a clip and ignores one that is not there")
    func removeByIdentity() {
        let store = ClipStore()
        store.add(Clip.fixture("old"))
        store.add(Clip.fixture("new"))
        store.remove(Clip.fixture("new"))
        #expect(store.clips.map(\.text) == ["old"])
        store.remove(Clip.fixture("never added"))
        #expect(store.count == 1)
    }

    /// How the bezel finds the clip it is showing again after the history
    /// has moved underneath it.
    @Test("reports where a clip is now, or nothing when it is gone")
    func firstIndexFollowsTheClip() {
        let store = ClipStore()
        store.add(Clip.fixture("old"))
        store.add(Clip.fixture("shown"))
        #expect(store.firstIndex(of: Clip.fixture("shown")) == 0)

        store.add(Clip.fixture("copied while the bezel was open"))
        #expect(store.firstIndex(of: Clip.fixture("shown")) == 1)

        store.remove(Clip.fixture("shown"))
        #expect(store.firstIndex(of: Clip.fixture("shown")) == nil)
    }

    /// The bezel reads a clip, the user walks and then deletes, and a copy in
    /// another application lands in between — shifting every index down by
    /// one. Removing by position would take the wrong clip, with the right
    /// one still on screen.
    @Test("removes the clip it was given even after the history shifted")
    func removeSurvivesAShiftedHistory() {
        let store = ClipStore()
        store.add(Clip.fixture("old"))
        store.add(Clip.fixture("shown"))
        let shown = Clip.fixture("shown")

        store.add(Clip.fixture("copied while the bezel was open"))
        store.remove(shown)

        #expect(store.clips.map(\.text) == ["copied while the bezel was open", "old"])
    }

    @Test("moves a clip to the top keeping its app and date")
    func moveToTopPreservesMetadata() {
        let store = ClipStore()
        let older = Clip.fixture("older", app: "Safari", at: 100)
        store.add(older)
        store.add(Clip.fixture("newer", app: "Terminal", at: 200))
        store.moveToTop(older)
        #expect(store.clips.map(\.text) == ["older", "newer"])
        #expect(store.clips.first?.appName == "Safari")
        #expect(store.clips.first?.date == Date(timeIntervalSince1970: 100))
    }

    /// The caller may be holding a copy read before the list shifted, so the
    /// stored clip's own metadata wins over the one passed in.
    @Test("keeps the stored clip's metadata, not the caller's copy")
    func moveToTopPrefersTheStoredClip() {
        let store = ClipStore()
        store.add(Clip.fixture("shared", app: "Safari", at: 100))
        store.add(Clip.fixture("other"))
        store.moveToTop(Clip.fixture("shared", app: "Stale", at: 999))
        #expect(store.clips.first?.appName == "Safari")
        #expect(store.clips.first?.date == Date(timeIntervalSince1970: 100))
    }

    @Test("ignores a clip that is not in the history")
    func moveToTopOfAnAbsentClip() {
        let store = ClipStore()
        store.add(Clip.fixture("only"))
        store.moveToTop(Clip.fixture("never added"))
        #expect(store.clips.map(\.text) == ["only"])
    }

    @Test("an empty query returns the newest clips up to the limit")
    func searchWithEmptyQuery() {
        let store = ClipStore()
        for text in ["one", "two", "three"] { store.add(Clip.fixture(text)) }
        #expect(store.search("", limit: 2).map(\.text) == ["three", "two"])
    }

    @Test("matches anywhere in the text, ignoring case")
    func searchMatchesSubstringIgnoringCase() {
        let store = ClipStore()
        store.add(Clip.fixture("Hello World"))
        store.add(Clip.fixture("goodbye"))
        #expect(store.search("LO WO", limit: 10).map(\.text) == ["Hello World"])
    }

    @Test("keeps newest-first order among matches")
    func searchKeepsOrder() {
        let store = ClipStore()
        store.add(Clip.fixture("alpha one"))
        store.add(Clip.fixture("beta"))
        store.add(Clip.fixture("alpha two"))
        #expect(store.search("alpha", limit: 10).map(\.text) == ["alpha two", "alpha one"])
    }

    @Test("caps matches at the limit")
    func searchCapsAtLimit() {
        let store = ClipStore()
        for text in ["match 1", "match 2", "match 3"] { store.add(Clip.fixture(text)) }
        #expect(store.search("match", limit: 2).count == 2)
    }

    @Test("returns nothing when nothing matches")
    func searchWithNoMatches() {
        let store = ClipStore()
        store.add(Clip.fixture("hello"))
        #expect(store.search("nothing like it", limit: 10).isEmpty)
    }

    /// The rows show collapsed whitespace, but the search runs over the real
    /// text, so a phrase broken across a newline still matches.
    @Test("matches across the original line breaks")
    func searchMatchesAcrossNewlines() {
        let store = ClipStore()
        store.add(Clip.fixture("first line\nsecond line"))
        #expect(store.search("second", limit: 10).count == 1)
    }

    @Test("announces every change to the list once", arguments: [
        "add", "remove", "clear", "moveToTop", "replaceText",
        "rememberCountLowered", "rememberCountRaised",
    ])
    func announcesChanges(mutation: String) {
        let store = ClipStore(rememberCount: 40)
        store.add(Clip.fixture("seed one"))
        store.add(Clip.fixture("seed two"))

        var changes = 0
        store.onChange = { changes += 1 }

        switch mutation {
        case "add": store.add(Clip.fixture("another"))
        case "remove": store.remove(Clip.fixture("seed two"))
        case "clear": store.clear()
        case "moveToTop": store.moveToTop(Clip.fixture("seed one"))
        case "replaceText": store.replaceText(of: Clip.fixture("seed one"), with: "edited")
        case "rememberCountLowered": store.rememberCount = 1
        case "rememberCountRaised": store.rememberCount = 80
        default: Issue.record("unknown mutation \(mutation)")
        }

        #expect(changes == 1)
    }

    /// A change that was rejected is not a change. Announcing one would
    /// cause a save on, for instance, every pasteboard poll
    /// that turned out to hold nothing worth keeping.
    @Test("stays silent when a mutation changes nothing", arguments: [
        "whitespace", "removeAbsent", "moveAbsent", "moveFirst",
        "sameRememberCount", "replaceWithSameText", "replaceWithBlank",
    ])
    func staysSilentWhenNothingChanges(mutation: String) {
        let store = ClipStore()
        store.add(Clip.fixture("only"))

        var changes = 0
        store.onChange = { changes += 1 }

        switch mutation {
        case "whitespace": store.add(Clip.fixture("   \n  "))
        case "sameRememberCount":
            let unchanged = store.rememberCount
            store.rememberCount = unchanged
        case "removeAbsent": store.remove(Clip.fixture("never added"))
        case "moveAbsent": store.moveToTop(Clip.fixture("never added"))
        case "moveFirst": store.moveToTop(Clip.fixture("only"))
        case "replaceWithSameText": store.replaceText(of: Clip.fixture("only"), with: "only")
        case "replaceWithBlank": store.replaceText(of: Clip.fixture("only"), with: " \n ")
        default: Issue.record("unknown mutation \(mutation)")
        }

        #expect(changes == 0)
    }

    /// Loading is not a change worth writing straight back to disk.
    @Test("does not announce a load")
    func loadIsNotAChange() {
        let store = ClipStore()
        var changes = 0
        store.onChange = { changes += 1 }
        store.load([Clip.fixture("from disk")])
        #expect(changes == 0)
        #expect(store.clips.map(\.text) == ["from disk"])
    }

    @Test("a load is trimmed to the remember count")
    func loadTrims() {
        let store = ClipStore(rememberCount: 2)
        store.load([Clip.fixture("1"), Clip.fixture("2"), Clip.fixture("3")])
        #expect(store.clips.map(\.text) == ["1", "2"])
    }

    @Test("a load replaces whatever was there")
    func loadReplaces() {
        let store = ClipStore()
        store.add(Clip.fixture("existing"))
        store.load([Clip.fixture("from disk")])
        #expect(store.clips.map(\.text) == ["from disk"])
    }

    @Test("clear empties the history")
    func clearEmpties() {
        let store = ClipStore()
        store.add(Clip.fixture("a"))
        store.clear()
        #expect(store.count == 0)
    }
}
