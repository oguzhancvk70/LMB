import Foundation
import os

public enum Log {
    private static let logger = Logger(subsystem: "com.oguzhancevik.lmb", category: "lmb")
    private static let lock = NSLock()
    nonisolated(unsafe) private static var filePath: String?
    nonisolated(unsafe) public static var echo = false
    public static let maxBytes = 5 * 1024 * 1024

    public static func enableFile(_ path: String) {
        lock.withLock { filePath = path }
        try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent,
                                                 withIntermediateDirectories: true)
    }

    public static func info(_ m: String) { write("INFO", m); logger.info("\(m, privacy: .public)") }
    public static func error(_ m: String) { write("ERROR", m); logger.error("\(m, privacy: .public)") }

    private static func write(_ level: String, _ m: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) [\(level)] \(m)\n"
        if echo { FileHandle.standardError.write(line.data(using: .utf8)!) }
        lock.withLock {
            guard let p = filePath else { return }
            rotateIfNeeded(p)
            if let h = FileHandle(forWritingAtPath: p) {
                h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close()
            } else {
                FileManager.default.createFile(atPath: p, contents: line.data(using: .utf8))
            }
        }
    }

    private static func rotateIfNeeded(_ p: String) {
        let fm = FileManager.default
        guard let size = (try? fm.attributesOfItem(atPath: p))?[.size] as? Int, size > maxBytes else { return }
        try? fm.removeItem(atPath: p + ".2")
        try? fm.moveItem(atPath: p + ".1", toPath: p + ".2")
        try? fm.moveItem(atPath: p, toPath: p + ".1")
    }

    public static func tail(_ n: Int) -> [String] {
        guard let p = lock.withLock({ filePath }),
              let s = try? String(contentsOfFile: p, encoding: .utf8) else { return [] }
        return Array(s.split(separator: "\n").suffix(n).map(String.init))
    }
}
