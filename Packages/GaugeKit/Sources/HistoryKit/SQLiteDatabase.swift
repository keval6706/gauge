import Foundation
import SQLite3

/// A failure reported by SQLite.
public enum HistoryStoreError: Error, Equatable {
    /// SQLite's result code and message.
    case sqlite(code: Int32, message: String)

    /// A corruption error with `message`, for damage SQLite reports as text (such as `quick_check`).
    static func corruption(_ message: String) -> HistoryStoreError { .sqlite(code: SQLITE_CORRUPT, message: message) }

    /// A can't-open error with `message`, for failures outside SQLite (such as creating the folder).
    static func cantOpen(_ message: String) -> HistoryStoreError { .sqlite(code: SQLITE_CANTOPEN, message: message) }

    /// True when SQLite says the file is damaged or isn't a database at all.
    var isCorruption: Bool {
        guard case .sqlite(let code, _) = self else { return false }
        let primary = code & 0xFF
        return primary == SQLITE_CORRUPT || primary == SQLITE_NOTADB
    }
}

/// A thin wrapper around one SQLite connection. Not `Sendable`: the store's actor owns it.
final class SQLiteDatabase {
    private var handle: OpaquePointer?

    /// Opens or creates the database at `url`.
    init(url: URL) throws {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX
        let code = sqlite3_open_v2(url.path, &handle, flags, nil)
        guard code == SQLITE_OK else {
            let error = Self.error(code: code, handle: handle)
            sqlite3_close_v2(handle)
            handle = nil
            throw error
        }
    }

    deinit { close() }

    /// Closes the connection; later calls fail.
    func close() {
        sqlite3_close_v2(handle)
        handle = nil
    }

    /// Runs one or more statements that return no rows.
    func execute(_ sql: String) throws {
        try check(sqlite3_exec(handle, sql, nil, nil, nil))
    }

    /// Compiles one statement.
    func prepare(_ sql: String) throws -> SQLiteStatement {
        var statement: OpaquePointer?
        try check(sqlite3_prepare_v2(handle, sql, -1, &statement, nil))
        return SQLiteStatement(statement, database: self)
    }

    /// Runs `body` inside a transaction, committing on success and rolling back if it throws.
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE")
        do {
            let result = try body()
            try execute("COMMIT")
            return result
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// The first column of the first row `sql` returns, or nil when it returns none.
    func scalarInteger(_ sql: String) throws -> Int64? {
        let statement = try prepare(sql)
        return try statement.step() ? statement.int64(at: 0) : nil
    }

    /// The first column of the first row `sql` returns, as text.
    func scalarText(_ sql: String) throws -> String? {
        let statement = try prepare(sql)
        return try statement.step() ? statement.text(at: 0) : nil
    }

    /// Throws unless `code` is one of `accepted`.
    func check(_ code: Int32, accepting accepted: Set<Int32> = [SQLITE_OK]) throws {
        guard accepted.contains(code) else { throw Self.error(code: code, handle: handle) }
    }

    private static func error(code: Int32, handle: OpaquePointer?) -> HistoryStoreError {
        guard let handle else {
            return .sqlite(code: code, message: String(cString: sqlite3_errstr(code)))
        }
        return .sqlite(code: sqlite3_errcode(handle), message: String(cString: sqlite3_errmsg(handle)))
    }
}

/// One compiled statement; finalized when released.
final class SQLiteStatement {
    private let statement: OpaquePointer?
    private let database: SQLiteDatabase

    fileprivate init(_ statement: OpaquePointer?, database: SQLiteDatabase) {
        self.statement = statement
        self.database = database
    }

    deinit { sqlite3_finalize(statement) }

    /// Binds `value` to the 1-based parameter `index`.
    func bind(_ value: Int64, at index: Int32) throws {
        try database.check(sqlite3_bind_int64(statement, index, value))
    }

    /// Binds `value` to the 1-based parameter `index`.
    func bind(_ value: Double, at index: Int32) throws {
        try database.check(sqlite3_bind_double(statement, index, value))
    }

    /// Binds `value` to the 1-based parameter `index`.
    func bind(_ value: String, at index: Int32) throws {
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        try database.check(sqlite3_bind_text(statement, index, value, -1, transient))
    }

    /// Advances; true while a row is available, false when done.
    @discardableResult
    func step() throws -> Bool {
        let code = sqlite3_step(statement)
        try database.check(code, accepting: [SQLITE_ROW, SQLITE_DONE])
        return code == SQLITE_ROW
    }

    /// Rewinds the statement and clears its bindings so it can run again.
    func reset() throws {
        try database.check(sqlite3_reset(statement))
        try database.check(sqlite3_clear_bindings(statement))
    }

    /// The 0-based column `index` of the current row.
    func int64(at index: Int32) -> Int64 { sqlite3_column_int64(statement, index) }

    /// The 0-based column `index` of the current row.
    func double(at index: Int32) -> Double { sqlite3_column_double(statement, index) }

    /// The 0-based column `index` of the current row.
    func text(at index: Int32) -> String {
        sqlite3_column_text(statement, index).map { String(cString: $0) } ?? ""
    }
}
