import Foundation
import SQLite3

/// What SQLite reported. The code only: its messages can quote the values
/// involved, and those are the user's clipboard.
struct SQLiteError: Error, Equatable {
    let code: Int32

    /// The file is not a database, or no longer a whole one — as opposed to
    /// one that is fine and cannot be reached right now.
    var meansDamage: Bool { code == SQLITE_CORRUPT || code == SQLITE_NOTADB }
}

enum SQLiteValue {
    case text(String?)
    case integer(Int)
    case real(Double)
}

/// The little of SQLite's C interface the history needs.
///
/// The system's own library, so Pastry goes on having no dependencies. This
/// is the only file that knows about it.
final class SQLiteConnection {
    private let handle: OpaquePointer

    /// Opens an existing file. Creating it is the caller's business, because
    /// its permissions are.
    init(url: URL) throws {
        var handle: OpaquePointer?
        let code = sqlite3_open_v2(
            url.path(percentEncoded: false), &handle, SQLITE_OPEN_READWRITE, nil
        )
        guard code == SQLITE_OK, let handle else {
            // SQLite hands back a connection even when opening it failed.
            sqlite3_close_v2(handle)
            throw SQLiteError(code: code)
        }
        self.handle = handle
    }

    deinit {
        sqlite3_close_v2(handle)
    }

    /// Runs a statement that returns nothing worth reading.
    ///
    /// Values are bound rather than written into the SQL, which is what lets
    /// a clipping contain any text at all.
    func run(_ sql: String, _ values: SQLiteValue...) throws {
        try query(sql, values) { _ in }
    }

    func rows<T>(_ sql: String, _ row: (SQLiteRow) -> T) throws -> [T] {
        var rows: [T] = []
        try query(sql, []) { rows.append(row($0)) }
        return rows
    }

    /// All of `body` or none of it.
    func transaction(_ body: () throws -> Void) throws {
        try run("BEGIN IMMEDIATE")
        do {
            try body()
            try run("COMMIT")
        } catch {
            // Fails when SQLite has rolled back by itself, which is as good.
            try? run("ROLLBACK")
            throw error
        }
    }

    private func query(_ sql: String, _ values: [SQLiteValue], each: (SQLiteRow) -> Void) throws {
        var statement: OpaquePointer?
        try check(sqlite3_prepare_v2(handle, sql, -1, &statement, nil))
        defer { sqlite3_finalize(statement) }
        guard let statement else { throw SQLiteError(code: SQLITE_MISUSE) }

        for (index, value) in values.enumerated() {
            try check(bind(value, at: Int32(index + 1), of: statement))
        }
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return }
            guard code == SQLITE_ROW else { throw SQLiteError(code: code) }
            each(SQLiteRow(statement: statement))
        }
    }

    private func bind(_ value: SQLiteValue, at index: Int32, of statement: OpaquePointer) -> Int32 {
        switch value {
        case .integer(let integer):
            return sqlite3_bind_int64(statement, index, Int64(integer))
        case .real(let real):
            return sqlite3_bind_double(statement, index, real)
        case .text(nil):
            return sqlite3_bind_null(statement, index)
        case .text(var text?):
            // With its length, not as a C string: that would end at the first
            // NUL, and a clipping can contain one.
            return text.withUTF8 { bytes in
                bytes.withMemoryRebound(to: CChar.self) { characters in
                    // An empty string may have no address, and a null one
                    // would be bound as NULL.
                    guard let address = characters.baseAddress else {
                        return sqlite3_bind_text(statement, index, "", 0, Self.transient)
                    }
                    return sqlite3_bind_text64(
                        statement, index, address, sqlite3_uint64(characters.count),
                        Self.transient, UInt8(SQLITE_UTF8)
                    )
                }
            }
        }
    }

    /// Tells SQLite to copy what is bound. The C macro does not import.
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private func check(_ code: Int32) throws {
        guard code == SQLITE_OK else { throw SQLiteError(code: code) }
    }
}

/// The row a query is at. Good only until the closure it was passed to returns.
struct SQLiteRow {
    fileprivate let statement: OpaquePointer

    func text(_ column: Int32) -> String? {
        guard let bytes = sqlite3_column_text(statement, column) else { return nil }
        let count = Int(sqlite3_column_bytes(statement, column))
        return String(decoding: UnsafeBufferPointer(start: bytes, count: count), as: UTF8.self)
    }

    func integer(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
    func real(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
}
