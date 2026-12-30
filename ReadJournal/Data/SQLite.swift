import Foundation
import SQLite3

enum SQLiteValue {
    case text(String)
    case int(Int)
    case double(Double)
    case null

    var sqliteText: String {
        switch self {
        case .text(let s): return s
        case .int(let i): return "\(i)"
        case .double(let d): return "\(d)"
        case .null: return ""
        }
    }
}

/// 极简 SQLite3 封装；无第三方依赖，支持只读打开离线包。
final class SQLiteHandle {
    private var handle: OpaquePointer?
    private let path: String

    init(path: String, readOnly: Bool) throws {
        self.path = path
        let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
        let rc = sqlite3_open_v2(path, &handle, flags, nil)
        guard rc == SQLITE_OK, let h = handle else {
            let msg = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "未知错误"
            sqlite3_close(handle)
            throw NSError(domain: "SQLiteHandle", code: Int(rc),
                          userInfo: [NSLocalizedDescriptionKey: "打开 \(path) 失败：\(msg)"])
        }
        _ = h
        sqlite3_busy_timeout(handle, 3000)
    }

    deinit { sqlite3_close(handle) }

    func query(_ sql: String, _ params: [SQLiteValue] = []) -> [[String: SQLiteValue]] {
        guard let h = handle else { return [] }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(h, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
            NSLog("SQLite prepare failed: %@ (%@)", sql, String(cString: sqlite3_errmsg(h)))
            return []
        }
        defer { sqlite3_finalize(s) }
        bind(params, to: s)

        let columnCount = Int(sqlite3_column_count(s))
        var rows: [[String: SQLiteValue]] = []
        while sqlite3_step(s) == SQLITE_ROW {
            var row: [String: SQLiteValue] = [:]
            for i in 0..<columnCount {
                let name = String(cString: sqlite3_column_name(s, Int32(i)))
                let type = sqlite3_column_type(s, Int32(i))
                switch type {
                case SQLITE_INTEGER:
                    row[name] = .int(Int(sqlite3_column_int64(s, Int32(i))))
                case SQLITE_FLOAT:
                    row[name] = .double(sqlite3_column_double(s, Int32(i)))
                case SQLITE_TEXT:
                    let ptr = sqlite3_column_text(s, Int32(i))
                    row[name] = .text(ptr.map { String(cString: $0) } ?? "")
                default:
                    row[name] = .null
                }
            }
            rows.append(row)
        }
        return rows
    }

    func execute(_ sql: String, _ params: [SQLiteValue] = []) throws {
        guard let h = handle else { return }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(h, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
            throw NSError(domain: "SQLiteHandle", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(h))])
        }
        defer { sqlite3_finalize(s) }
        bind(params, to: s)
        let rc = sqlite3_step(s)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            throw NSError(domain: "SQLiteHandle", code: Int(rc),
                          userInfo: [NSLocalizedDescriptionKey: String(cString: sqlite3_errmsg(h))])
        }
    }

    func scalarString(_ sql: String, _ params: [SQLiteValue] = []) -> String? {
        query(sql, params).first?.values.first?.sqliteText
    }

    func scalarInt(_ sql: String, _ params: [SQLiteValue] = []) -> Int {
        guard let v = query(sql, params).first?.values.first else { return 0 }
        if case .int(let n) = v { return n }
        return Int(v.sqliteText) ?? 0
    }

    func transaction(_ block: () throws -> Void) throws {
        try execute("BEGIN TRANSACTION")
        do {
            try block()
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private func bind(_ params: [SQLiteValue], to stmt: OpaquePointer) {
        for (idx, value) in params.enumerated() {
            let pos = Int32(idx + 1)
            switch value {
            case .text(let s): sqlite3_bind_text(stmt, pos, s, -1, SQLITE_TRANSIENT)
            case .int(let i): sqlite3_bind_int64(stmt, pos, Int64(i))
            case .double(let d): sqlite3_bind_double(stmt, pos, d)
            case .null: sqlite3_bind_null(stmt, pos)
            }
        }
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

extension Dictionary where Key == String, Value == SQLiteValue {
    func string(_ key: String) -> String? {
        guard let v = self[key], case .text(let s) = v else { return nil }
        return s
    }
    func int(_ key: String) -> Int {
        guard let v = self[key] else { return 0 }
        if case .int(let n) = v { return n }
        return Int(v.sqliteText) ?? 0
    }
    func bool(_ key: String) -> Bool { int(key) != 0 }
}
