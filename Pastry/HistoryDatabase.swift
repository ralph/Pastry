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

    private struct Row: Equatable {
        let clip: Clip
        /// Where the clip stands: the highest is the newest. Numbers rather
        /// than positions, so that a clip arriving at the top is one row
        /// written instead of all of them.
        let rank: Int
    }

    private struct UnknownVersion: Error {}

    private let url: URL
    private let legacy: LegacyHistory
    /// Nil until `load()` has opened the file, and for good if it could not.
    private var connection: SQLiteConnection?
    /// What the file holds, for `save(_:)` to compare with.
    private var saved: [Clip.ID: Row] = [:]

    init(url: URL = HistoryDatabase.defaultURL) {
        self.url = url
        legacy = LegacyHistory(url: url.deletingLastPathComponent().appending(path: "history.json"))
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
            return try open()
        } catch let error as SQLiteError where error.meansDamage {
            Log.clipboard.error("the history is damaged, setting it aside: \(error.code)")
            url.setAside(as: "history.damaged.sqlite")
            // It belongs to the file just moved, and SQLite would try to
            // apply it to the new one.
            try? FileManager.default.removeItem(at: url.appendingToName("-journal"))
        } catch {
            return startWithoutFile(after: error)
        }

        do {
            return try open()
        } catch {
            return startWithoutFile(after: error)
        }
    }

    private func startWithoutFile(after error: Error) -> [Clip] {
        let code = (error as? SQLiteError)?.code ?? Int32((error as NSError).code)
        Log.clipboard.error("could not open the history, not saving it: \(code)")
        return []
    }

    private func open() throws -> [Clip] {
        try createFileIfNeeded()
        let connection = try SQLiteConnection(url: url)

        // Overwrites what is deleted instead of only forgetting where it was,
        // and keeps no log beside the file that old text could linger in. A
        // password edited out of a clipping should be gone from here.
        try connection.run("PRAGMA secure_delete = ON")
        try connection.run("PRAGMA journal_mode = DELETE")

        let version = try connection.rows("PRAGMA user_version") { $0.integer(0) }.first
        let rows = switch version {
        case 0: try create(in: connection)
        case Self.schemaVersion: try read(from: connection)
        default: throw UnknownVersion()
        }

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
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        let path = url.path(percentEncoded: false)
        guard !FileManager.default.fileExists(atPath: path) else { return }
        FileManager.default.createFile(
            atPath: path, contents: nil, attributes: [.posixPermissions: 0o600]
        )
    }

    /// Sets up a new file, with the clips from before there was a database.
    ///
    /// In one transaction with the version, so that being cut short leaves a
    /// file the next launch starts over with.
    private func create(in connection: SQLiteConnection) throws -> [Row] {
        let rows = ranked(legacy.load())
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

    private func read(from connection: SQLiteConnection) throws -> [Row] {
        try connection.rows("""
            SELECT id, text, appName, appBundleURL, date, rank FROM clip ORDER BY rank DESC
            """) { row in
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
    }

    /// Makes the file hold exactly `clips`, writing only what is different.
    ///
    /// A write that failed needs no bookkeeping: the difference is still
    /// there the next time this is called.
    ///
    /// - Returns: whether the file now holds them.
    @discardableResult
    func save(_ clips: [Clip]) -> Bool {
        guard let connection else { return false }

        let rows = ranked(clips)
        let changed = rows.filter { saved[$0.clip.id] != $0 }
        let kept = Set(clips.map(\.id))
        let removed = saved.keys.filter { !kept.contains($0) }
        guard !changed.isEmpty || !removed.isEmpty else { return true }

        do {
            try connection.transaction {
                for id in removed {
                    try connection.run("DELETE FROM clip WHERE id = ?", .text(id.uuidString))
                }
                for row in changed { try write(row, to: connection) }
            }
        } catch {
            Log.clipboard.error("could not write the history: \((error as? SQLiteError)?.code ?? 0)")
            return false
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
        rows.reserveCapacity(clips.count)
        for clip in clips.reversed() {
            let current = saved[clip.id]?.rank ?? 0
            below = current > below ? current : below + 1
            rows.append(Row(clip: clip, rank: below))
        }
        return rows.reversed()
    }
}

private extension URL {
    func appendingToName(_ suffix: String) -> URL {
        deletingLastPathComponent().appending(path: lastPathComponent + suffix)
    }
}
