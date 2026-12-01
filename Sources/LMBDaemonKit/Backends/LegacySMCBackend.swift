import Foundation
import LMBCore

public final class LegacySMCBackend: ChargeBackend, @unchecked Sendable {
    public let id = BackendID.legacySMC
    enum Variant: String { case chte, ch0bc }
    private let variant = Locked<Variant?>(nil)
    private let caps = Locked<Set<Capability>>([])
    private let last = Locked<Bool?>(nil)
    public let extraKeys = Locked<[String: String]>([:])
    let smc = SMC.shared

    public init() {}
    public var capabilities: Set<Capability> { caps.value }

    private func sized(_ key: String, _ n: UInt32) async -> Bool {
        (try? await smc.keyInfo(key))?.size == n
    }

    public func probe() async -> ProbeResult {
        var extra: [String: String] = [:]
        for k in ["CH0I", "CH0J"] {
            do { extra[k] = try await smc.read(k).hex } catch { extra[k] = "\(error)" }
        }
        extraKeys.value = extra
        var candidates: [(Variant, [String], [UInt8])] = []
        if await sized("CHTE", 4) { candidates.append((.chte, ["CHTE"], [1, 0, 0, 0])) }
        if await sized("CH0B", 1), await sized("CH0C", 1) { candidates.append((.ch0bc, ["CH0B", "CH0C"], [2])) }
        if await smc.dryRun, let c = candidates.first {
            variant.value = c.0
            caps.value = [.limitAny, .pauseCharging, .worksInSleep]
            return .readOnly("dry-run: yazma testi atlandı")
        }
        guard !candidates.isEmpty else {
            caps.value = []
            return .unavailable("CHTE / CH0B / CH0C yok")
        }
        var lastError = ""
        for (v, keys, test) in candidates {
            var ok = true
            for k in keys {
                let (t, _) = await SMCDiagnostics.reversibleWrite(k, test, settle: 0)
                if !(t.ok && t.restored) { ok = false; lastError = "\(k): \(t.error ?? "geri okuma farklı")" }
            }
            if ok {
                variant.value = v
                caps.value = [.limitAny, .pauseCharging, .worksInSleep]
                return .works
            }
        }
        caps.value = []
        return .readOnly(lastError)
    }

    private func write(_ inhibit: Bool) async throws {
        switch variant.value {
        case .chte: try await smc.write("CHTE", inhibit ? [1, 0, 0, 0] : [0, 0, 0, 0])
        case .ch0bc:
            try await smc.write("CH0B", [inhibit ? 2 : 0])
            try await smc.write("CH0C", [inhibit ? 2 : 0])
        case nil: return
        }
    }

    public func apply(_ d: Decision) async throws {
        guard let inhibit = d.chargeInhibit, variant.value != nil, last.value != inhibit else { return }
        try await write(inhibit)
        last.value = inhibit
        Log.info("legacy inhibit → \(inhibit)")
    }

    public func adopt(_ r: ProbeResult) async {
        guard r.works else { caps.value = []; return }
        if await sized("CHTE", 4) { variant.value = .chte } else if await sized("CH0B", 1) { variant.value = .ch0bc } else { caps.value = []; return }
        caps.value = [.limitAny, .pauseCharging, .worksInSleep]
    }

    public func resetToSafeDefaults() async {
        if variant.value == nil {
            if await sized("CHTE", 4) { variant.value = .chte } else if await sized("CH0B", 1) { variant.value = .ch0bc }
        }
        guard variant.value != nil else { return }
        do { try await write(false); last.value = false; Log.info("SafeReset: legacy inhibit kaldırıldı") }
        catch { Log.error("SafeReset legacy: \(error)") }
    }
}
