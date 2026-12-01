import Foundation
import LMBCore

public struct StoredConfig: Codable, Sendable {
    public var settings = Settings()
    public var runtime = RuntimeState()
    public init() {}
}

public struct ConfigStore: Sendable {
    public let path: String
    public init(path: String = LMB.configPath) { self.path = path }

    public func load() -> StoredConfig {
        guard let d = FileManager.default.contents(atPath: path),
              let c = try? IPCCoding.decoder.decode(StoredConfig.self, from: d) else { return StoredConfig() }
        return c
    }

    public func save(_ c: StoredConfig) {
        let dir = (path as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .secondsSince1970
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(c) else { return }
        let tmp = path + ".tmp"
        guard FileManager.default.createFile(atPath: tmp, contents: data, attributes: [.posixPermissions: 0o644]) else {
            Log.error("config yazılamadı: \(tmp)"); return
        }
        if rename(tmp, path) != 0 { Log.error("config rename hatası: \(errno)") }
    }

    public static func ownerUID() -> uid_t? {
        guard let s = try? String(contentsOfFile: LMB.ownerPath, encoding: .utf8),
              let v = UInt32(s.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        return v
    }
}
