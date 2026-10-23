import Foundation
import CSQLite

public enum LingoError: LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

/// Confine each connection to its owning actor / thread. Never interpolate user values in SQL.
public final class SQLiteDatabase {
    private var handle: OpaquePointer?
    public init(url: URL, readOnly: Bool = false) throws {
        let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE
        guard sqlite3_open_v2(url.path, &handle, flags | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            if let handle { sqlite3_close(handle) }; handle = nil
            throw LingoError.message("无法打开本地数据库，请检查文件权限。")
        }
        sqlite3_busy_timeout(handle, 3000)
        if !readOnly { try execute("PRAGMA foreign_keys = ON"); try execute("PRAGMA journal_mode = WAL") }
    }
    deinit { sqlite3_close(handle) }
    public func execute(_ sql: String, _ values: [String?] = []) throws {
        let statement = try prepare(sql, values)
        defer { sqlite3_finalize(statement) }
        let status = sqlite3_step(statement)
        guard status == SQLITE_DONE || status == SQLITE_ROW else { throw failure() }
    }
    public func rows(_ sql: String, _ values: [String?] = []) throws -> [[String: String]] {
        let statement = try prepare(sql, values)
        defer { sqlite3_finalize(statement) }
        var result: [[String: String]] = []
        while true {
            let status = sqlite3_step(statement)
            if status == SQLITE_DONE { return result }
            guard status == SQLITE_ROW else { throw failure() }
            var row: [String: String] = [:]
            for i in 0..<sqlite3_column_count(statement) {
                guard let name=sqlite3_column_name(statement,i) else { continue }
                // Read the type before any coercion: REAL-to-text formatting differs
                // across OS versions and can lose a bit of the stored IEEE value.
                if sqlite3_column_type(statement,i) == SQLITE_FLOAT {
                    row[String(cString:name)]=String(sqlite3_column_double(statement,i))
                } else if let value=sqlite3_column_text(statement,i) {
                    row[String(cString:name)]=String(cString:value)
                }
            }
            result.append(row)
        }
    }
    public func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE")
        do { try body(); try execute("COMMIT") }
        catch { try? execute("ROLLBACK"); throw error }
    }
    private func prepare(_ sql: String, _ values: [String?]) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw failure() }
        for (index, value) in values.enumerated() {
            let result: Int32
            if let value {
                result = sqlite3_bind_text(statement, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            } else { result = sqlite3_bind_null(statement, Int32(index + 1)) }
            if result != SQLITE_OK { sqlite3_finalize(statement); throw failure() }
        }
        return statement
    }
    private func failure() -> LingoError { .message("本地数据操作失败，请重试或检查磁盘空间。") }
}
