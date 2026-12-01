import Foundation
import LMBCore

public final class LEDController: ChargeBackend, @unchecked Sendable {
    public let id = BackendID.led
    public static let key = "ACLC"
    public static let values: [LEDState: UInt8] = [.system: 0x00, .off: 0x01, .green: 0x03, .orange: 0x04]
    private let caps = Locked<Set<Capability>>([])
    private let last = Locked<LEDState?>(nil)
    let smc = SMC.shared

    public init() {}
    public var capabilities: Set<Capability> { caps.value }

    public func probe() async -> ProbeResult {
        guard (try? await smc.keyInfo(Self.key))?.size == 1 else { caps.value = []; return .unavailable("ACLC yok") }
        if await smc.dryRun { caps.value = [.led]; return .readOnly("dry-run: yazma testi atlandı") }
        let (t, _) = await SMCDiagnostics.reversibleWrite(Self.key, [Self.values[.off]!], settle: 0.3)
        guard t.ok, t.restored else { caps.value = []; return .readOnly(t.error ?? "geri okunan değer farklı") }
        caps.value = [.led]
        return .works
    }

    public func apply(_ d: Decision) async throws {
        guard !capabilities.isEmpty, last.value != d.led, let v = Self.values[d.led] else { return }
        try await smc.write(Self.key, [v])
        last.value = d.led
    }

    public func adopt(_ r: ProbeResult) async {
        let exists = (try? await smc.keyInfo(Self.key))?.size == 1
        caps.value = r.works && exists ? [.led] : []
    }

    public func resetToSafeDefaults() async {
        guard (try? await smc.keyInfo(Self.key))?.size == 1 else { return }
        do { try await smc.write(Self.key, [0x00]); last.value = .system; Log.info("SafeReset: ACLC=00") }
        catch { Log.error("SafeReset ACLC: \(error)") }
    }
}
