import Foundation
import SQLite3

/// Opens a database file with the test's own SQLite handle, to check what the store wrote.
final class SQLiteProbe {
    private var handle: OpaquePointer?

    init(_ url: URL) throws {
        guard sqlite3_open(url.path, &handle) == SQLITE_OK else {
            sqlite3_close(handle)
            throw ProbeError.failed("open")
        }
    }

    deinit { sqlite3_close(handle) }

    /// Runs SQL that returns nothing.
    func execute(_ sql: String) throws {
        guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw ProbeError.failed(sql) }
    }

    /// The first column of every row `sql` returns, as integers.
    func integers(_ sql: String) throws -> [Int64] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else {
            throw ProbeError.failed(sql)
        }
        defer { sqlite3_finalize(statement) }
        var values: [Int64] = []
        while sqlite3_step(statement) == SQLITE_ROW { values.append(sqlite3_column_int64(statement, 0)) }
        return values
    }

    enum ProbeError: Error { case failed(String) }
}
