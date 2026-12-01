import Foundation
import IOKit
import SMCKit
import LMBCore

public struct SMCValue: Sendable, Codable, Equatable {
    public var key: String
    public var size: UInt32
    public var type: String
    public var bytes: [UInt8]
    public var hex: String { bytes.map { String(format: "%02x", $0) }.joined() }
}

public enum SMCError: Error, CustomStringConvertible, Sendable {
    case openFailed(kern_return_t)
    case io(String, kern_return_t)
    case zeroSize(String)
    case verifyFailed(String)
    case dryRun

    public var description: String {
        switch self {
        case .openFailed(let kr): return "AppleSMC açılamadı: \(SMCError.name(kr))"
        case .io(let k, let kr): return "\(k): \(SMCError.name(kr))"
        case .zeroSize(let k): return "\(k): boyut 0 (yer tutucu)"
        case .verifyFailed(let k): return "\(k): geri okunan değer farklı"
        case .dryRun: return "dry-run"
        }
    }

    public static func name(_ kr: kern_return_t) -> String {
        switch UInt32(bitPattern: kr) {
        case 0xe00002c1: return "0xe00002c1 (not privileged)"
        case 0xe00002f0: return "0xe00002f0 (not found)"
        case 0xe00002c2: return "0xe00002c2 (bad argument)"
        case 0xe00002e2: return "0xe00002e2 (not permitted)"
        case 0xe00002be: return "0xe00002be (size 0)"
        case 0xe00002bc: return "0xe00002bc (error, smc result \(smc_last_result()))"
        default: return String(format: "0x%08x", UInt32(bitPattern: kr))
        }
    }

    public var isNotPrivileged: Bool {
        if case .io(_, let kr) = self { return UInt32(bitPattern: kr) == 0xe00002c1 }
        return false
    }
}

public actor SMC {
    public static let shared = SMC()
    private var conn: io_connect_t = 0
    public var dryRun = false

    public init() {}

    public func setDryRun(_ v: Bool) { dryRun = v }

    private func connection() throws -> io_connect_t {
        if conn != 0 { return conn }
        var c: io_connect_t = 0
        let kr = smc_open(&c)
        guard kr == KERN_SUCCESS else { throw SMCError.openFailed(kr) }
        conn = c
        return c
    }

    private static func fourcc(_ t: UInt32) -> String {
        let b = [UInt8(t >> 24 & 0xff), UInt8(t >> 16 & 0xff), UInt8(t >> 8 & 0xff), UInt8(t & 0xff)]
        return String(bytes: b.map { $0 == 0 ? 32 : $0 }, encoding: .ascii) ?? "????"
    }

    public func keyInfo(_ key: String) throws -> (size: UInt32, type: String) {
        let c = try connection()
        var info = SMCKeyInfo()
        let kr = key.withCString { smc_key_info(c, $0, &info) }
        guard kr == KERN_SUCCESS else { throw SMCError.io(key, kr) }
        return (info.dataSize, SMC.fourcc(info.dataType))
    }

    public func read(_ key: String) throws -> SMCValue {
        let c = try connection()
        var buf = [UInt8](repeating: 0, count: 32)
        var size: UInt32 = 0, type: UInt32 = 0
        let kr = key.withCString { smc_read(c, $0, &buf, &size, &type) }
        if kr == kIOReturnNoResources { throw SMCError.zeroSize(key) }
        guard kr == KERN_SUCCESS else { throw SMCError.io(key, kr) }
        return SMCValue(key: key, size: size, type: SMC.fourcc(type), bytes: Array(buf.prefix(Int(size))))
    }

    public func write(_ key: String, _ bytes: [UInt8], verify: Bool = true) throws {
        let info = try keyInfo(key)
        guard info.size > 0 else { throw SMCError.zeroSize(key) }
        guard info.size == bytes.count else { throw SMCError.io(key, kIOReturnBadArgument) }
        if dryRun {
            Log.info("dry-run: SMC \(key) <- \(bytes.map { String(format: "%02x", $0) }.joined())")
            return
        }
        let c = try connection()
        let kr = key.withCString { verify ? smc_write(c, $0, bytes, UInt32(bytes.count)) : smc_write_raw(c, $0, bytes, UInt32(bytes.count)) }
        if kr == kIOReturnNotWritable { throw SMCError.verifyFailed(key) }
        guard kr == KERN_SUCCESS else {
            let e = SMCError.io(key, kr)
            if e.isNotPrivileged { Log.error("SMC \(key) yazma: kIOReturnNotPrivileged (0xe00002c1)") }
            throw e
        }
    }

    public func allKeys() throws -> [String] {
        let c = try connection()
        var count: UInt32 = 0
        let kr = smc_key_count(c, &count)
        guard kr == KERN_SUCCESS else { throw SMCError.io("#KEY", kr) }
        var keys: [String] = []
        var out = [CChar](repeating: 0, count: 5)
        for i in 0..<count where smc_key_at(c, i, &out) == KERN_SUCCESS {
            keys.append(String(decoding: out.prefix(4).map { UInt8(bitPattern: $0) }, as: UTF8.self))
        }
        return keys
    }
}
