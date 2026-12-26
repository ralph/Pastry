import Foundation
import Testing
@testable import Pastry

/// Against real files in a temporary directory: what matters here is what
/// ends up on disk.
@Suite("HistoryDatabase")
@MainActor
final class HistoryDatabaseTests {
    private let directory = URL.temporaryDirectory
        .appending(path: "PastryTests-\(UUID().uuidString)/Pastry")

    deinit {
        try? FileManager.default.removeItem(at: directory.deletingLastPathComponent())
    }

    private var url: URL { file("history.sqlite") }
    private var legacyURL: URL { file("history.json") }

    private func file(_ name: String) -> URL { directory.appending(path: name) }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    private func permissions(of url: URL) throws -> Int16 {
        let attributes = try FileManager.default.attributesOfItem(
            atPath: url.path(percentEncoded: false)
        )
        return try #require(attributes[.posixPermissions] as? NSNumber).int16Value
    }

    private func opened() -> HistoryDatabase {
        let database = HistoryDatabase(url: url)
        _ = database.load()
        return database
    }

    /// What the next launch would find.
    private func reloaded() -> [Clip] { HistoryDatabase(url: url).load() }

    /// The file as 1.0.0 wrote it: `JSONEncoder`'s own date format, newest
    /// first, and no ids.
    private func writeLegacyFile(_ json: String = """
        [{"text":"newest","appName":"Safari","appBundleURL":"file:///Applications/Safari.app/",
          "date":787000000.123456},
         {"text":"oldest","date":786000000}]
        """) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(json.utf8).write(to: legacyURL)
    }

    // MARK: - Saving and loading

    @Test("starts empty")
    func startsEmpty() {
        #expect(reloaded().isEmpty)
    }

    @Test("gives back exactly what was saved", arguments: [
        "plain", "", "line\nbreak\ttab", "Umlaute äöü, 👩‍👩‍👧, e\u{301}",
        "before\0after", "'; DROP TABLE clip; --",
    ])
    func roundTrip(text: String) {
        let clips = [
            Clip(
                text: text,
                source: SourceApp(
                    name: "Safari", bundleURL: URL(fileURLWithPath: "/Applications/Säfari 2.app")
                ),
                // A date with a fraction, as real ones have.
                date: Date()
            ),
            Clip(text: "from nowhere", source: nil, date: Date(timeIntervalSince1970: 0.1)),
        ]
        #expect(opened().save(clips))
        #expect(reloaded() == clips)
    }

    /// The one rule the difference has to keep, over every way the history
    /// changes, checked against a fresh read each time.
    @Test("the file follows every change to the history")
    func followsTheStore() {
        let database = opened()
        let store = ClipStore(rememberCount: 4)
        store.onChange = { database.save(store.clips) }
        func check(_ expected: [String], line: Int = #line) {
            #expect(store.clips.map(\.text) == expected, "line \(line)")
            #expect(reloaded() == store.clips, "line \(line)")
        }

        for text in ["a", "b", "c", "d"] { store.add(Clip.fixture(text)) }
        check(["d", "c", "b", "a"])
        store.add(Clip.fixture("e"))
        check(["e", "d", "c", "b"])
        store.moveToTop(Clip.fixture("c"))
        check(["c", "e", "d", "b"])
        store.replaceText(of: Clip.fixture("d"), with: "D")
        check(["c", "e", "D", "b"])
        store.remove(Clip.fixture("e"))
        check(["c", "D", "b"])
        store.add(Clip.fixture("b", app: "Terminal", at: 5))
        check(["b", "c", "D"])
        store.rememberCount = 1
        check(["b"])
        store.clear()
        check([])
        store.add(Clip.fixture("again"))
        check(["again"])
    }

    @Test("any order can be saved, not only one the store produces")
    func savesAnyOrder() {
        let database = opened()
        let clips = ["a", "b", "c", "d"].map { Clip.fixture($0) }
        for order in [clips, clips.reversed(), [clips[2], clips[0], clips[3], clips[1]]] {
            database.save(order)
            #expect(reloaded() == order)
        }
    }

    /// Copying something is the common case, and it must not cost a write of
    /// the whole history. Counted by the database itself, with a trigger.
    @Test("writes only the clips that changed")
    func writesOnlyTheDifference() throws {
        let database = opened()
        var clips = (0..<50).map { Clip.fixture("\($0)") }
        database.save(clips)

        let observer = try SQLiteConnection(url: url)
        try observer.run("CREATE TABLE written (id TEXT)")
        for event in ["INSERT", "UPDATE"] {
            try observer.run("""
                CREATE TRIGGER on_\(event) AFTER \(event) ON clip
                BEGIN INSERT INTO written VALUES (new.id); END
                """)
        }
        func written() throws -> Int {
            try observer.rows("SELECT count(*) FROM written") { $0.integer(0) }[0]
        }

        clips.insert(Clip.fixture("new"), at: 0)
        database.save(clips)
        #expect(try written() == 1)

        clips.insert(clips.remove(at: 30), at: 0)
        database.save(clips)
        #expect(try written() == 2)

        database.save(clips)
        #expect(try written() == 2)
    }

    @Test("a failed write is made good by the next one")
    func recoversFromAFailedWrite() throws {
        let database = opened()
        let blocker = try SQLiteConnection(url: url)
        try blocker.run("BEGIN EXCLUSIVE")
        #expect(!database.save([Clip.fixture("a")]))
        try blocker.run("COMMIT")

        #expect(database.save([Clip.fixture("b"), Clip.fixture("a")]))
        #expect(reloaded().map(\.text) == ["b", "a"])
    }

    // MARK: - What stays private

    /// The point of editing a password out of a clipping.
    @Test("text that was edited out or deleted is gone from the file")
    func leavesNoTrace() throws {
        let database = opened()
        // Long enough to need pages of its own, which are freed differently.
        let long = String(repeating: "hunter2-long ", count: 2_000)
        let kept = Clip.fixture("kept")
        let edited = Clip.fixture("password hunter2-edited")
        database.save([kept, edited, Clip.fixture("hunter2-deleted"), Clip.fixture(long)])
        #expect(try Data(contentsOf: url).range(of: Data("hunter2".utf8)) != nil)

        database.save([kept, Clip.fixture("password", id: edited.id)])

        #expect(try Data(contentsOf: url).range(of: Data("hunter2".utf8)) == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
            == ["history.sqlite"])
    }

    @Test("only the owner can read the file and its directory")
    func isOwnerOnly() throws {
        opened().save([Clip.fixture("secret")])
        #expect(try permissions(of: url) == 0o600)
        #expect(try permissions(of: directory) == 0o700)
    }

    // MARK: - Moving over from history.json

    @Test("takes over the clips from 1.0.0 and deletes their file")
    func importsTheLegacyFile() throws {
        try writeLegacyFile()

        let clips = HistoryDatabase(url: url).load()

        #expect(clips.map(\.text) == ["newest", "oldest"])
        #expect(clips[0].appName == "Safari")
        #expect(clips[0].appBundleURL == URL(string: "file:///Applications/Safari.app/"))
        #expect(clips[0].date == Date(timeIntervalSinceReferenceDate: 787_000_000.123456))
        #expect(clips[1].appName == nil)
        #expect(!exists(legacyURL))
        #expect(reloaded() == clips, "and the ids stay the same from then on")
    }

    /// An empty file is what being cut short before the commit leaves.
    @Test("starts over after a launch that was cut short")
    func importsAfterAnInterruptedAttempt() throws {
        try writeLegacyFile()
        try Data().write(to: url)
        #expect(reloaded().map(\.text) == ["newest", "oldest"])
        #expect(!exists(legacyURL))
    }

    @Test("goes on with a legacy file that was already being moved over")
    func importsAfterARename() throws {
        try writeLegacyFile()
        try FileManager.default.moveItem(at: legacyURL, to: file("history.imported.json"))
        #expect(reloaded().map(\.text) == ["newest", "oldest"])
        #expect(!exists(file("history.imported.json")))
    }

    @Test("an imported file that could not be deleted is not taken over twice")
    func deletesALeftoverImportedFile() throws {
        opened().save([Clip.fixture("current")])
        try writeLegacyFile()
        try FileManager.default.moveItem(at: legacyURL, to: file("history.imported.json"))
        #expect(reloaded().map(\.text) == ["current"])
        #expect(!exists(file("history.imported.json")))
    }

    /// Someone went back to 1.0.0 for a while. What was copied then is in
    /// that file and nowhere else.
    @Test("a history.json written after the move is left alone")
    func keepsALaterLegacyFile() throws {
        opened().save([Clip.fixture("current")])
        try writeLegacyFile()
        #expect(reloaded().map(\.text) == ["current"])
        #expect(exists(legacyURL))
    }

    @Test("a legacy file that cannot be read is kept under another name")
    func setsAsideAnUnreadableLegacyFile() throws {
        try writeLegacyFile("this is not JSON")
        #expect(reloaded().isEmpty)
        #expect(reloaded().isEmpty)
        #expect(!exists(legacyURL))
        #expect(try Data(contentsOf: file("history.unreadable.json")) == Data("this is not JSON".utf8))
    }

    /// Going on would delete it: it still has its old name.
    @Test("an unreadable legacy file that cannot be renamed is not deleted")
    func keepsAnUnreadableLegacyFileItCannotRename() throws {
        try writeLegacyFile("this is not JSON")
        let blocker = file("history.unreadable.json")
        try Data("earlier".utf8).write(to: blocker)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: blocker.path(percentEncoded: false))
        defer {
            try? FileManager.default.setAttributes(
                [.immutable: false], ofItemAtPath: blocker.path(percentEncoded: false)
            )
        }
        #expect(reloaded().isEmpty)
        #expect(try Data(contentsOf: file("history.imported.json")) == Data("this is not JSON".utf8))
    }

    // MARK: - A file that cannot be used

    @Test("erasing leaves nothing of the history on disk")
    func erasesEverything() throws {
        let database = opened()
        database.save([Clip.fixture("hunter2 known")])
        // Another copy of the app, which this one knows nothing of.
        let other = opened()
        other.save([Clip.fixture("hunter2 known"), Clip.fixture("hunter2 unknown")])
        for name in ["history.damaged.sqlite", "history.unreadable.json", "history.imported.json", "history.json"] {
            try Data("hunter2".utf8).write(to: file(name))
        }

        database.eraseAll()

        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
            == ["history.sqlite"])
        #expect(try Data(contentsOf: url).range(of: Data("hunter2".utf8)) == nil)
        #expect(database.save([Clip.fixture("after")]))
        #expect(reloaded().map(\.text) == ["after"])
    }

    @Test("a damaged file is set aside and a new one started")
    func setsAsideADamagedFile() throws {
        opened().save([Clip.fixture("before")])
        let damaged = Data(repeating: 0x41, count: 8_192)
        try damaged.write(to: url)

        let database = HistoryDatabase(url: url)
        #expect(database.load().isEmpty)
        #expect(database.save([Clip.fixture("after")]))

        #expect(reloaded().map(\.text) == ["after"])
        #expect(try Data(contentsOf: file("history.damaged.sqlite")) == damaged)
    }

    /// Reading the clips never touches the index on their ids, so damage
    /// there shows only once something is written.
    @Test("damage that only a write runs into does not end the saving")
    func startsOverWhenAWriteFindsDamage() throws {
        let clips = (0..<20).map { Clip.fixture("\($0)") }
        opened().save(clips)
        let layout = try SQLiteConnection(url: url)
        let page = try layout.rows("SELECT rootpage FROM sqlite_schema WHERE type = 'index'") { $0.integer(0) }[0]
        let size = try layout.rows("PRAGMA page_size") { $0.integer(0) }[0]
        var bytes = try Data(contentsOf: url)
        bytes.replaceSubrange((page - 1) * size ..< page * size, with: Data(repeating: 0x41, count: size))
        try bytes.write(to: url)

        let database = HistoryDatabase(url: url)
        #expect(database.load() == clips)
        let changed = [Clip.fixture("new")] + clips
        #expect(database.save(changed))

        #expect(reloaded() == changed)
        #expect(exists(file("history.damaged.sqlite")))
    }

    @Test("a recovery that fails is tried again by the next save")
    func retriesTheRecovery() throws {
        opened().save([Clip.fixture("before")])
        try Data(repeating: 0x41, count: 8_192).write(to: url)
        let path = file("history.damaged.sqlite").path(percentEncoded: false)
        try Data().write(to: file("history.damaged.sqlite"))
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: path)

        let database = opened()
        #expect(!database.save([Clip.fixture("a")]))
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: path)

        #expect(database.save([Clip.fixture("b"), Clip.fixture("a")]))
        #expect(reloaded().map(\.text) == ["b", "a"])
        #expect(try Data(contentsOf: file("history.damaged.sqlite")).first == 0x41)
    }

    @Test("saves an edit that changes only how an accent is written")
    func savesNormalization() {
        let database = opened()
        database.save([Clip.fixture("e\u{301}", id: Clip.fixture("x").id)])
        database.save([Clip.fixture("\u{e9}", id: Clip.fixture("x").id)])
        #expect(reloaded().map { Array($0.text.utf8) } == [[0xC3, 0xA9]])
    }

    @Test("waits for another process that is just finishing a write")
    func waitsForABriefLock() async throws {
        opened().save([Clip.fixture("a")])
        let other = try SQLiteConnection(url: url)
        try other.run("BEGIN EXCLUSIVE")
        let release = Task.detached {
            try await Task.sleep(for: .milliseconds(100))
            try other.run("COMMIT")
        }
        #expect(reloaded().map(\.text) == ["a"])
        try await release.value
    }

    /// Someone who went back to an older Pastry. Saving would delete rows
    /// this version could not even read.
    @Test("a later version's file is left alone")
    func leavesALaterVersionAlone() throws {
        opened().save([Clip.fixture("from the future")])
        let future = try SQLiteConnection(url: url)
        try future.run("PRAGMA user_version = 99")
        try future.run("PRAGMA journal_mode = WAL")
        try future.run("PRAGMA wal_checkpoint(TRUNCATE)")
        let before = try Data(contentsOf: url)

        let database = HistoryDatabase(url: url)
        #expect(database.load().isEmpty)
        #expect(!database.save([Clip.fixture("now")]))

        #expect(try Data(contentsOf: url) == before)
    }

    /// `applicationWillTerminate` saves, and runs in a hosted test too.
    @Test("saves nothing before it has loaded")
    func doesNotSaveUnloaded() {
        #expect(!HistoryDatabase(url: url).save([Clip.fixture("a")]))
        #expect(!exists(url))
    }

    @Test("the default location is inside Application Support")
    func defaultLocation() {
        #expect(HistoryDatabase.defaultURL.path(percentEncoded: false)
            .hasSuffix("/Application Support/Pastry/history.sqlite"))
    }
}
