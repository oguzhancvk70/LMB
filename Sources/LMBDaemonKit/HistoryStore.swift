import Foundation
import SQLite3
import LMBCore

public final class HistoryStore: @unchecked Sendable {
    private var db: OpaquePointer?
    private let lock = NSLock()
    public static let retention: TimeInterval = 90 * 86400

    public init(path: String = LMB.historyPath) {
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        if sqlite3_open(path, &db) != SQLITE_OK { Log.error("history açılamadı: \(path)"); db = nil; return }
        exec("""
        CREATE TABLE IF NOT EXISTS samples(
          ts INTEGER PRIMARY KEY, percent INTEGER, temp REAL, health REAL, charging INTEGER);
        """)
    }

    deinit { sqlite3_close(db) }

    private func exec(_ sql: String) { sqlite3_exec(db, sql, nil, nil, nil) }

    public func record(_ s: BatterySnapshot) {
        lock.withLock {
            guard let db else { return }
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO samples VALUES(?,?,?,?,?)", -1, &st, nil) == SQLITE_OK else { return }
            defer { sqlite3_finalize(st) }
            sqlite3_bind_int64(st, 1, Int64(s.date.timeIntervalSince1970))
            sqlite3_bind_int(st, 2, Int32(s.percent))
            if let t = s.temperatureC { sqlite3_bind_double(st, 3, t) } else { sqlite3_bind_null(st, 3) }
            if let h = s.healthPercent { sqlite3_bind_double(st, 4, h) } else { sqlite3_bind_null(st, 4) }
            sqlite3_bind_int(st, 5, s.isCharging ? 1 : 0)
            sqlite3_step(st)
        }
    }

    public func prune(now: Date = Date()) {
        lock.withLock { exec("DELETE FROM samples WHERE ts < \(Int64(now.timeIntervalSince1970 - Self.retention))") }
    }

    public func query(_ range: HistoryRange, now: Date = Date()) -> [HistoryPoint] {
        lock.withLock {
            guard let db else { return [] }
            let bucket: Int64 = switch range { case .day: 300; case .week: 1800; case .month: 7200 }
            let sql = """
            SELECT (ts / \(bucket)) * \(bucket) AS b, CAST(ROUND(AVG(percent)) AS INTEGER), AVG(temp), AVG(health), MAX(charging)
            FROM samples WHERE ts >= ? GROUP BY b ORDER BY b
            """
            var st: OpaquePointer?
            guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return [] }
            defer { sqlite3_finalize(st) }
            sqlite3_bind_int64(st, 1, Int64(now.timeIntervalSince1970 - range.seconds))
            var out: [HistoryPoint] = []
            while sqlite3_step(st) == SQLITE_ROW {
                out.append(HistoryPoint(
                    date: Date(timeIntervalSince1970: TimeInterval(sqlite3_column_int64(st, 0))),
                    percent: Int(sqlite3_column_int(st, 1)),
                    temperatureC: sqlite3_column_type(st, 2) == SQLITE_NULL ? nil : sqlite3_column_double(st, 2),
                    healthPercent: sqlite3_column_type(st, 3) == SQLITE_NULL ? nil : sqlite3_column_double(st, 3),
                    charging: sqlite3_column_int(st, 4) != 0))
            }
            return out
        }
    }
}
