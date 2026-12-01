import Foundation
import LMBCore

public final class AdapterCutoffBackend: ChargeBackend, @unchecked Sendable {
    public let id = BackendID.adapterCutoff
    public static let key = "CHIE"
    public static let cut: [UInt8] = [0x08]
    public static let on: [UInt8] = [0x00]
    private let caps = Locked<Set<Capability>>([])
    private let last = Locked<Bool?>(nil)
    let smc = SMC.shared

    public init() {}
    public var capabilities: Set<Capability> { caps.value }

    public func probe() async -> ProbeResult {
        guard let info = try? await smc.keyInfo(Self.key), info.size == 1 else {
            caps.value = []
            return .unavailable("CHIE yok")
        }
        if await smc.dryRun { caps.value = [.disableAdapter]; return .readOnly("dry-run: yazma testi atlandı") }
        guard PowerSource.onAC() else {
            caps.value = []
            return .unavailable("Fiş takılı değil; CHIE testi için adaptör gerekli")
        }
        let flag = Locked(false)
        let (t, _) = await SMCDiagnostics.reversibleWrite(Self.key, Self.cut, settle: 0) {
            for _ in 0..<16 {
                Thread.sleep(forTimeInterval: 0.5)
                if !PowerSource.onAC() { flag.value = true; break }
            }
            return ""
        }
        let effective = flag.value
        guard t.restored else {
            Log.error("CHIE geri yüklenemedi, tekrar deneniyor")
            try? await smc.write(Self.key, Self.on)
            caps.value = []
            return .readOnly("geri yükleme hatası: \(t.error ?? "")")
        }
        guard t.ok else { caps.value = []; return .readOnly(t.error ?? "geri okunan değer farklı") }
        guard effective else { caps.value = []; return .readOnly("yazılıyor ama güç kaynağı değişmedi") }
        caps.value = [.disableAdapter]
        return .works
    }

    public func apply(_ d: Decision) async throws {
        guard let enabled = d.adapterEnabled, !capabilities.isEmpty, last.value != enabled else { return }
        try await smc.write(Self.key, enabled ? Self.on : Self.cut)
        last.value = enabled
        Log.info("adaptör → \(enabled ? "açık" : "kesik")")
    }

    public func adopt(_ r: ProbeResult) async {
        let exists = (try? await smc.keyInfo(Self.key))?.size == 1
        caps.value = r.works && exists ? [.disableAdapter] : []
    }

    public func resetToSafeDefaults() async {
        guard (try? await smc.keyInfo(Self.key))?.size == 1 else { return }
        do { try await smc.write(Self.key, Self.on); last.value = true; Log.info("SafeReset: CHIE=00") }
        catch { Log.error("SafeReset CHIE: \(error)") }
    }
}
