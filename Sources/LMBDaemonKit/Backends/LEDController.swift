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

    private func exists() async -> Bool { (try? await smc.keyInfo(Self.key))?.size == 1 }

    // ACLC geri okuması sistemin o anki LED durumunu verir; yazma kabulü kr == 0 ile ölçülür
    public func probe() async -> ProbeResult {
        guard await exists() else { caps.value = []; return .unavailable("ACLC yok") }
        if await smc.dryRun { caps.value = [.led]; return .readOnly("dry-run: yazma testi atlandı") }
        do {
            try await smc.write(Self.key, [Self.values[.green]!], verify: false)
            try? await Task.sleep(for: .milliseconds(300))
            try await smc.write(Self.key, [0x00], verify: false)
            last.value = .system
            caps.value = [.led]
            return .works
        } catch {
            caps.value = []
            return .readOnly("\(error)")
        }
    }

    public func adopt(_ r: ProbeResult) async {
        let ok = await exists()
        caps.value = r.works && ok ? [.led] : []
    }

    // sistem LED'i ezebildiği için system dışı durumlar her tick'te yeniden yazılır
    public func apply(_ d: Decision) async throws {
        guard !capabilities.isEmpty, let v = Self.values[d.led] else { return }
        if d.led == .system && last.value == .system { return }
        try await smc.write(Self.key, [v], verify: false)
        if last.value != d.led { Log.info("LED → \(d.led.rawValue)") }
        last.value = d.led
    }

    public func resetToSafeDefaults() async {
        guard await exists() else { return }
        do { try await smc.write(Self.key, [0x00], verify: false); last.value = .system; Log.info("SafeReset: ACLC=00") }
        catch { Log.error("SafeReset ACLC: \(error)") }
    }
}
