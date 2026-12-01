import Foundation

public enum LMB {
    public static let version = "1.0.0"
    public static let socketPath = "/var/run/com.oguzhancevik.lmb.sock"
    public static let dirtyPath = "/var/run/com.oguzhancevik.lmb.dirty"
    public static let supportDir = "/Library/Application Support/LMB"
    public static let configPath = supportDir + "/config.json"
    public static let historyPath = supportDir + "/history.sqlite"
    public static let ownerPath = supportDir + "/owner"
    public static let logPath = "/Library/Logs/LMB/lmbd.log"
    public static let helperLabel = "com.oguzhancevik.lmb.helper"
    public static let helperPath = "/Library/PrivilegedHelperTools/com.oguzhancevik.lmb.helper"
    public static let daemonPlistPath = "/Library/LaunchDaemons/com.oguzhancevik.lmb.helper.plist"
}

public enum Command: String, Codable, Sendable {
    case status, getSettings, setSettings, startTopUp, cancelTopUp, startDischarge, stopDischarge
    case startCalibration, cancelCalibration, probe, history, logs, safeReset, version
    case disableLimit, debugForceVerifyFail
}

public enum JSONValue: Codable, Sendable, Equatable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSONValue].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n): try c.encode(n)
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    public static func from<T: Encodable>(_ v: T) throws -> JSONValue {
        try IPCCoding.decoder.decode(JSONValue.self, from: IPCCoding.encoder.encode(v))
    }

    public func to<T: Decodable>(_ t: T.Type) throws -> T {
        try IPCCoding.decoder.decode(T.self, from: IPCCoding.encoder.encode(self))
    }

    public subscript(_ k: String) -> JSONValue? {
        if case .object(let o) = self { return o[k] }
        return nil
    }

    public var string: String? { if case .string(let s) = self { return s }; return nil }
    public var int: Int? { if case .number(let n) = self { return Int(n) }; return nil }
}

public enum IPCCoding {
    public static let encoder: JSONEncoder = {
        let e = JSONEncoder(); e.dateEncodingStrategy = .secondsSince1970; e.outputFormatting = [.sortedKeys]; return e
    }()
    public static let decoder: JSONDecoder = {
        let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d
    }()
}

public struct IPCRequest: Codable, Sendable {
    public var id: UUID
    public var cmd: Command
    public var args: JSONValue?
    public init(cmd: Command, args: JSONValue? = nil) { id = UUID(); self.cmd = cmd; self.args = args }
}

public struct IPCResponse: Codable, Sendable {
    public var id: UUID
    public var ok: Bool
    public var data: JSONValue?
    public var error: String?
    public init(id: UUID, ok: Bool, data: JSONValue? = nil, error: String? = nil) {
        self.id = id; self.ok = ok; self.data = data; self.error = error
    }
}

public enum HistoryRange: String, Codable, Sendable, CaseIterable {
    case day, week, month
    public var seconds: TimeInterval { switch self { case .day: 86400; case .week: 7 * 86400; case .month: 30 * 86400 } }
}

public struct HistoryPoint: Codable, Sendable, Identifiable {
    public var date: Date
    public var percent: Int
    public var temperatureC: Double?
    public var healthPercent: Double?
    public var charging: Bool
    public var id: Date { date }
    public init(date: Date, percent: Int, temperatureC: Double?, healthPercent: Double?, charging: Bool) {
        self.date = date; self.percent = percent; self.temperatureC = temperatureC
        self.healthPercent = healthPercent; self.charging = charging
    }
}
