import Foundation
import LMBCore

public enum SMCDiagnostics {
    public static let interestingPrefixes = ["CH", "AC", "bf", "B0"]
    public static let knownKeys = ["CHTE", "CH0B", "CH0C", "CH0I", "CH0J", "CHIE", "ACLC", "bfD0", "bfE0", "bfF0", "CHWA", "CHLS"]

    public struct Row: Codable, Sendable {
        public var key: String
        public var size: UInt32?
        public var type: String?
        public var value: String?
        public var error: String?
    }

    public static func row(_ key: String) async -> Row {
        do {
            let info = try await SMC.shared.keyInfo(key)
            do {
                let v = try await SMC.shared.read(key)
                return Row(key: key, size: v.size, type: v.type, value: v.hex)
            } catch {
                return Row(key: key, size: info.size, type: info.type, error: "\(error)")
            }
        } catch {
            return Row(key: key, error: "\(error)")
        }
    }

    public static func dump(allKeys: Bool) async -> (total: Int, rows: [Row], listError: String?) {
        var keys: [String] = []
        var listError: String?
        do { keys = try await SMC.shared.allKeys() } catch { listError = "\(error)" }
        let selected = allKeys ? keys : keys.filter { k in interestingPrefixes.contains { k.hasPrefix($0) } }
        var set = Set(selected)
        for k in knownKeys { set.insert(k) }
        var rows: [Row] = []
        for k in set.sorted() { rows.append(await row(k)) }
        return (keys.count, rows, listError)
    }

    public struct WriteTest: Codable, Sendable {
        public var key: String
        public var original: String?
        public var wrote: String
        public var readBack: String?
        public var restored: Bool
        public var ok: Bool
        public var error: String?
    }

    public static func reversibleWrite(_ key: String, _ test: [UInt8], settle: TimeInterval = 3, observe: (() -> String)? = nil) async -> (WriteTest, String?) {
        let hex = test.map { String(format: "%02x", $0) }.joined()
        var t = WriteTest(key: key, wrote: hex, restored: false, ok: false)
        var observation: String?
        let orig: SMCValue
        do { orig = try await SMC.shared.read(key) } catch { t.error = "okuma: \(error)"; return (t, nil) }
        t.original = orig.hex
        do {
            try await SMC.shared.write(key, test)
            t.readBack = try await SMC.shared.read(key).hex
            t.ok = t.readBack == hex
            if settle > 0 { try? await Task.sleep(for: .seconds(settle)) }
            observation = observe?()
        } catch {
            t.error = "yazma: \(error)"
        }
        do {
            try await SMC.shared.write(key, orig.bytes)
            t.restored = (try await SMC.shared.read(key).bytes) == orig.bytes
        } catch {
            t.error = (t.error ?? "") + " | geri yükleme: \(error)"
        }
        return (t, observation)
    }
}
