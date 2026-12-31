import Foundation

/// Keeps the clipboard history on disk.
///
/// A mirror, not the history itself: `ClipStore` holds that and every rule
/// about it, and this makes the file say the same. Main-actor isolated so
/// that writes cannot land out of order and bring back a deleted clip.
@MainActor
final class HistoryDatabase {
    /// Where the history lives in a real install.
    static let defaultURL = URL.applicationSupportDirectory.appending(path: "Pastry/history.sqlite")

    /// Written to the file, so a later version knows what it has in front of
    /// it — and so this one leaves a later version's file alone.
    private static let schemaVersion = 1

    private static let damagedName = "history.damaged.sqlite"

    private struct Row: Equatable {
        let clip: Clip
        /// Where the clip stands: the highest is the newest. Numbers rather
        /// than positions, so that a clip arriving at the top is one row
        /// written instead of all of them.
        let rank: Int
    }

    private struct UnknownVersion: Error {
        let version: Int
    }

    private let url: URL
    private let legacy: LegacyHistory
    /// Nil until `load()` has opened the file, and for good if it could not.
    private var connection: SQLiteConnection?
    /// What the file holds, for `save(_:)` to compare with.
    private var saved: [Clip.ID: Row] = [:]
    /// What is still to be done about a damaged file. Kept, so that a step
    /// that fails is tried again by the next `save(_:)`.
    private var recovery: Recovery?

    private enum Recovery {
        case setAside, startNew
    }

    init(url: URL = HistoryDatabase.defaultURL) {
        self.url = url
        legacy = LegacyHistory(directory: url.deletingLastPathComponent())
    }

    /// Opens the file and returns what is in it, newest first.
    ///
    /// Never throws. A damaged file is set aside and a new one started. If
    /// the file cannot be used for any other reason — the disk is full, or a
    /// later version of Pastry wrote it — the history starts empty and
    /// `save(_:)` does nothing until the next launch: writing the difference
    /// between an empty history and that file would delete everything in it.
    func load() -> [Clip] {
        do {
            do {
                return try open()
            } catch let error as SQLiteError where error.meansDamage {
                noteDamage(error)
                return try recover()
            }
        } catch {
            Log.clipboard.error(
                "could not open the history, not saving it: \(Self.describe(error), privacy: .public)"
            )
            return []
        }
    }

    /// Some of what a file holds, for the `pastry` command: it runs beside
    /// the app, which owns the file, and must leave it as it is.
    ///
    /// Only the clips asked for, because all of them together can be hundreds
    /// of megabytes.
    ///
    /// - Parameter choose: gets the ids of all clips, newest first, and
    ///   returns the positions of those to read.
    static func clips(
        in url: URL, choose: (_ ids: [String]) -> Range<Int>
    ) throws -> (clips: [(position: Int, clip: Clip)], total: Int) {
        // Nothing has been copied yet.
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return ([], 0) }
        let connection = try SQLiteConnection(url: url, isReadOnly: true)
        // The app may write between two reads. Closing the connection ends it.
        try connection.run("BEGIN")
        guard try version(of: connection) != 0 else { return ([], 0) }
        let ids = try connection.rows("SELECT id, rank FROM clip") { (id: $0.text(0) ?? "", rank: $0.integer(1)) }
            .sorted { $0.rank > $1.rank }
            .map(\.id)
        let clips = try choose(ids).flatMap { position in
            try connection.rows("\(selection) WHERE id = ?", .text(ids[position])) { (position, row($0).clip) }
        }
        return (clips, ids.count)
    }

    /// 0 for a new file.
    private static func version(of connection: SQLiteConnection) throws -> Int {
        let version = try connection.rows("PRAGMA user_version") { $0.integer(0) }.first ?? 0
        guard version == 0 || version == schemaVersion else { throw UnknownVersion(version: version) }
        return version
    }

    private func noteDamage(_ error: SQLiteError) {
        Log.clipboard.error("the history is damaged, starting a new file: \(error.code)")
        connection = nil
        saved = [:]
        recovery = .setAside
    }

    /// Two steps, because repeating the first after it has worked would put
    /// the new file in the place of the one worth keeping.
    private func recover() throws -> [Clip] {
        if recovery == .setAside {
            try url.setAside(as: Self.damagedName)
            // It belongs to the file just moved, and SQLite would try to
            // apply it to the new one.
            let journal = URL(filePath: url.path(percentEncoded: false) + "-journal")
            try? FileManager.default.removeItem(at: journal)
            recovery = .startNew
        }
        let clips = try open()
        recovery = nil
        return clips
    }

    /// Leaves nothing of the history on disk, for Clear All.
    ///
    /// More than saving an empty list. That deletes the clips this instance
    /// knows, and another one may have added some; and it leaves the files
    /// kept for recovering clippings by hand.
    func eraseAll() {
        do {
            try connection?.run("DELETE FROM clip")
            saved = [:]
        } catch {
            Log.clipboard.error(
                "could not erase the history: \(Self.describe(error), privacy: .public)"
            )
        }
        for name in [
            Self.damagedName, LegacyHistory.unreadableName, LegacyHistory.importedName, LegacyHistory.name,
        ] {
            let file = url.deletingLastPathComponent().appending(path: name)
            guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else { continue }
            do {
                try FileManager.default.removeItem(at: file)
            } catch {
                Log.clipboard.error(
                    "could not delete an old history file: \(Self.describe(error), privacy: .public)"
                )
            }
        }
    }

    /// What may be said about an error in the log: never its message, which
    /// can quote the user's clipboard.
    private static func describe(_ error: Error) -> String {
        switch error {
        case let error as SQLiteError: "SQLite \(error.code)"
        case let error as UnknownVersion: "schema version \(error.version)"
        default: "\((error as NSError).domain) \((error as NSError).code)"
        }
    }

    private func open() throws -> [Clip] {
        try createFileIfNeeded()
        let connection = try SQLiteConnection(url: url)

        // First, because the settings below already write to a file that is
        // in another journal mode.
        let version = try Self.version(of: connection)

        // Overwrites what is deleted instead of only forgetting where it was,
        // and keeps no log beside the file that old text could linger in. A
        // password edited out of a clipping should be gone from here.
        try connection.run("PRAGMA secure_delete = ON")
        try connection.run("PRAGMA journal_mode = DELETE")
        // Nor should SQLite put any of it into a temporary file elsewhere.
        try connection.run("PRAGMA temp_store = MEMORY")

        let rows = try version == 0 ? create(in: connection) : Self.read(from: connection)

        // The clips are committed by now, on this launch or an earlier one.
        legacy.delete()

        self.connection = connection
        saved = Dictionary(uniqueKeysWithValues: rows.map { ($0.clip.id, $0) })
        return rows.map(\.clip)
    }

    /// Made by hand rather than by SQLite, so it is never readable by anyone
    /// else, not even between being created and being restricted. SQLite
    /// takes an empty file for an empty database.
    private func createFileIfNeeded() throws {
        try Self.createDirectory(for: url)
        let path = url.path(percentEncoded: false)
        guard !FileManager.default.fileExists(atPath: path) else { return }
        FileManager.default.createFile(
            atPath: path, contents: nil, attributes: [.posixPermissions: 0o600]
        )
    }

    static func createDirectory(for file: URL) throws {
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
    }

    /// Sets up a new file, with the clips from before there was a database.
    ///
    /// In one transaction with the version, so that being cut short leaves a
    /// file the next launch starts over with.
    private func create(in connection: SQLiteConnection) throws -> [Row] {
        let rows = ranked(try legacy.load())
        try connection.transaction {
            // `date` is seconds since the reference date, which is what
            // `Date` holds: any other epoch would round.
            try connection.run("""
                CREATE TABLE clip (
                    id           TEXT PRIMARY KEY NOT NULL,
                    text         TEXT NOT NULL,
                    appName      TEXT,
                    appBundleURL TEXT,
                    date         REAL NOT NULL,
                    rank         INTEGER NOT NULL
                )
                """)
            for row in rows { try write(row, to: connection) }
            try connection.run("PRAGMA user_version = \(Self.schemaVersion)")
        }
        return rows
    }

    private static func read(from connection: SQLiteConnection) throws -> [Row] {
        // Sorted here, because SQLite would carry the whole text along.
        try connection.rows(selection, row: row).sorted { $0.rank > $1.rank }
    }

    private static let selection = "SELECT id, text, appName, appBundleURL, date, rank FROM clip"

    private static func row(_ row: SQLiteRow) -> Row {
        Row(
            clip: Clip(
                id: row.text(0).flatMap(UUID.init) ?? UUID(),
                text: row.text(1) ?? "",
                source: SourceApp(name: row.text(2), bundleURL: row.text(3).flatMap(URL.init)),
                date: Date(timeIntervalSinceReferenceDate: row.real(4))
            ),
            rank: row.integer(5)
        )
    }

    /// Makes the file hold exactly `clips`, writing only what is different.
    ///
    /// A write that failed needs no bookkeeping: the difference is still
    /// there the next time this is called.
    ///
    /// - Returns: whether the file now holds them.
    @discardableResult
    func save(_ clips: [Clip]) -> Bool {
        do {
            if recovery == nil {
                do {
                    return try write(clips)
                } catch let error as SQLiteError where error.meansDamage {
                    // Reading does not touch every page, so damage can show
                    // only now. All of it is in memory: a new file gets that.
                    noteDamage(error)
                }
            }
            _ = try recover()
            return try write(clips)
        } catch {
            Log.clipboard.error(
                "could not write the history: \(Self.describe(error), privacy: .public)"
            )
            return false
        }
    }

    private func write(_ clips: [Clip]) throws -> Bool {
        guard let connection else { return false }

        let rows = ranked(clips)
        let changed = rows.filter { saved[$0.clip.id] != $0 }
        let kept = Set(clips.map(\.id))
        let removed = saved.keys.filter { !kept.contains($0) }
        guard !changed.isEmpty || !removed.isEmpty else { return true }

        try connection.transaction {
            for id in removed {
                try connection.run("DELETE FROM clip WHERE id = ?", .text(id.uuidString))
            }
            for row in changed { try write(row, to: connection) }
        }
        saved = Dictionary(uniqueKeysWithValues: rows.map { ($0.clip.id, $0) })
        return true
    }

    private func write(_ row: Row, to connection: SQLiteConnection) throws {
        try connection.run(
            """
            INSERT INTO clip (id, text, appName, appBundleURL, date, rank) VALUES (?, ?, ?, ?, ?, ?)
            ON CONFLICT (id) DO UPDATE SET text = excluded.text, appName = excluded.appName,
                appBundleURL = excluded.appBundleURL, date = excluded.date, rank = excluded.rank
            """,
            .text(row.clip.id.uuidString),
            .text(row.clip.text),
            .text(row.clip.appName),
            .text(row.clip.appBundleURL?.absoluteString),
            .real(row.clip.date.timeIntervalSinceReferenceDate),
            .integer(row.rank)
        )
    }

    /// Gives every clip a rank above the one below it, leaving the rank it
    /// has in the file wherever that already does.
    private func ranked(_ clips: [Clip]) -> [Row] {
        var below = 0
        var rows: [Row] = []
        for clip in clips.reversed() {
            below = max(saved[clip.id]?.rank ?? 0, below + 1)
            rows.append(Row(clip: clip, rank: below))
        }
        return rows.reversed()
    }
}
