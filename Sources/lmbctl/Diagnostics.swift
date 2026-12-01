import Foundation
import LMBDaemonKit

enum Diag {
    static func shell(_ cmd: String) -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", cmd]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        try? p.run()
        let d = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func smcDump(all: Bool) async {
        let r = await SMCDiagnostics.dump(allKeys: all)
        print("toplam anahtar: \(r.total) \(r.listError ?? "")")
        for row in r.rows {
            print([row.key, row.size.map(String.init) ?? "-", row.type ?? "-", row.value ?? "-", row.error ?? ""].joined(separator: "\t"))
        }
    }

    static func smcTest(key: String, hex: String, hold: Double) async {
        var bytes: [UInt8] = []
        var s = Substring(hex)
        while s.count >= 2 { bytes.append(UInt8(s.prefix(2), radix: 16) ?? 0); s = s.dropFirst(2) }
        let (t, obs) = await SMCDiagnostics.reversibleWrite(key, bytes, settle: hold) {
            shell("pmset -g batt | head -2")
        }
        print("anahtar=\(t.key) orijinal=\(t.original ?? "-") yazılan=\(t.wrote) geri_okunan=\(t.readBack ?? "-") ok=\(t.ok) geri_yüklendi=\(t.restored)")
        if let e = t.error { print("hata: \(e)") }
        if let obs { print("gözlem (\(hold) sn sonra):\n\(obs)") }
    }

    static func native() {
        let c = PowerUIClient.shared
        print("PowerUI istemcisi: \(c.isAvailable)")
        print("MCL destekleniyor: \(c.isSupported)")
        print("MCL açık: \(c.isEnabled().map(String.init) ?? "?")")
        print("MCL limiti: \((try? c.limit()).map(String.init) ?? "okunamadı")")
        print("Geçerli değerler: \(c.availableLimits())")
    }

    static func nativeTest() {
        let c = PowerUIClient.shared
        do {
            let orig = try c.limit()
            let test = orig == 85 ? 90 : 85
            try c.setLimit(test)
            Thread.sleep(forTimeInterval: 1)
            let after = try c.limit()
            try c.setLimit(orig)
            Thread.sleep(forTimeInterval: 1)
            let final = try c.limit()
            print("native yazma testi: orijinal=\(orig) yazılan=\(test) okunan=\(after) geri_yüklenen=\(final) ok=\(after == test && final == orig)")
        } catch {
            print("native yazma testi başarısız: \(error)")
        }
    }

    static func ledTest() async {
        for v: UInt8 in [0x03, 0x04, 0x01, 0x02, 0x00] {
            do { try await SMC.shared.write("ACLC", [v], verify: false); print(String(format: "ACLC <- %02x yazıldı", v)) }
            catch { print(String(format: "ACLC <- %02x hata: ", v) + "\(error)") }
            var reads: [String] = []
            for _ in 0..<8 {
                try? await Task.sleep(for: .milliseconds(500))
                reads.append((try? await SMC.shared.read("ACLC").hex) ?? "?")
            }
            print("  okunan (0.5 sn aralık): " + reads.joined(separator: " "))
        }
        try? await SMC.shared.write("ACLC", [0x00], verify: false)
    }
}
