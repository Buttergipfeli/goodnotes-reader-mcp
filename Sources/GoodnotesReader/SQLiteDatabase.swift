import Foundation
import SQLite3

struct SQLiteError: LocalizedError {
    let description: String

    var errorDescription: String? { description }
}

enum SQLiteArgument {
    case text(String)
    case integer(Int)
}

enum SQLiteValue {
    case text(String)
    case integer(Int)
    case real(Double)
    case null
}

struct Row {
    fileprivate let values: [String: SQLiteValue]

    func string(_ column: String) -> String? {
        switch values[column] {
        case .text(let value): value
        case .integer(let value): String(value)
        case .real(let value): String(value)
        default: nil
        }
    }

    func int(_ column: String) -> Int? {
        switch values[column] {
        case .integer(let value): value
        case .real(let value): Int(exactly: value.rounded())
        case .text(let value): Int(value)
        default: nil
        }
    }

    func double(_ column: String) -> Double? {
        switch values[column] {
        case .real(let value): value
        case .integer(let value): Double(value)
        case .text(let value): Double(value)
        default: nil
        }
    }
}

final class SQLiteDatabase {
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private var handle: OpaquePointer?

    init(url: URL, busyTimeout: Int32 = 3000) throws {
        guard sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown error"
            sqlite3_close(handle)
            handle = nil
            throw SQLiteError(description: "Cannot open \(url.lastPathComponent): \(message)")
        }
        sqlite3_busy_timeout(handle, busyTimeout)
        sqlite3_create_function_v2(handle, "contains_text", 2, SQLITE_UTF8 | SQLITE_DETERMINISTIC, nil, { context, _, values in
            guard let values,
                  let text = sqlite3_value_text(values[0]),
                  let query = sqlite3_value_text(values[1]) else {
                sqlite3_result_int(context, 0)
                return
            }
            let found = String(cString: text).range(of: String(cString: query), options: .caseInsensitive) != nil
            sqlite3_result_int(context, found ? 1 : 0)
        }, nil, nil, nil)
        _ = try rows("PRAGMA query_only = ON")
        if try rows("PRAGMA journal_mode").first?.string("journal_mode") == "wal" { _ = try rows("BEGIN") }
    }

    deinit {
        sqlite3_close(handle)
    }

    func rows(_ sql: String, _ arguments: [SQLiteArgument] = []) throws -> [Row] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw currentError }
        defer { sqlite3_finalize(statement) }

        for (offset, argument) in arguments.enumerated() {
            let index = Int32(offset + 1)
            switch argument {
            case .text(let value): sqlite3_bind_text(statement, index, value, -1, Self.transient)
            case .integer(let value): sqlite3_bind_int64(statement, index, Int64(value))
            }
        }

        let columnCount = sqlite3_column_count(statement)
        let columnNames = (0..<columnCount).map { String(cString: sqlite3_column_name(statement, $0)) }
        var result: [Row] = []

        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { break }
            guard status == SQLITE_ROW else { throw currentError }
            var values: [String: SQLiteValue] = [:]
            for index in 0..<columnCount {
                values[columnNames[Int(index)]] = Self.value(of: statement, at: index)
            }
            result.append(Row(values: values))
        }
        return result
    }

    private var currentError: Error {
        sqlite3_errcode(handle) == SQLITE_BUSY ? GoodnotesError.busy : SQLiteError(description: String(cString: sqlite3_errmsg(handle)))
    }

    private static func value(of statement: OpaquePointer?, at index: Int32) -> SQLiteValue {
        switch sqlite3_column_type(statement, index) {
        case SQLITE_INTEGER: .integer(Int(sqlite3_column_int64(statement, index)))
        case SQLITE_FLOAT: .real(sqlite3_column_double(statement, index))
        case SQLITE_TEXT: .text(String(cString: sqlite3_column_text(statement, index)))
        default: .null
        }
    }
}
