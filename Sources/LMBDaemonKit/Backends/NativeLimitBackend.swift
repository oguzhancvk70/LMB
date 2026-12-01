import Foundation
import LMBCore

public final class NativeLimitBackend: ChargeBackend, @unchecked Sendable {
    public let id = BackendID.native
    private let client = PowerUIClient.shared
    private let caps = Locked<Set<Capability>>([])
    public let lastApplied = Locked<Int?>(nil)
    public let weTempDisabled = Locked(false)
    public let lastChangeAt = Locked(Date.distantPast)
    public let originalLimit = Locked<Int?>(nil)
    public let dryRun: Bool

    static var domain: CFString { "com.apple.smartcharging.topoffprotection" as CFString }

    public init(dryRun: Bool) { self.dryRun = dryRun }

    public var capabilities: Set<Capability> { caps.value }

    public func currentLimit() -> Int? { try? client.limit() }
    public var enabled: Bool? { client.isEnabled() }

    public func probe() async -> ProbeResult {
        guard client.isAvailable else { caps.value = []; return .unavailable("PowerUISmartChargeClient yok") }
        guard client.isSupported else { caps.value = []; return .unavailable("MCL desteklenmiyor") }
        let orig: Int
        do { orig = try client.limit() } catch { caps.value = []; return .unavailable("okunamadı: \(error)") }
        if dryRun { caps.value = [.limitNative80to100, .worksInSleep]; return .works }
        let test = orig == 85 ? 90 : 85
        do {
            try write(test)
            try? await Task.sleep(for: .milliseconds(800))
            let got = try client.limit()
            try write(orig)
            guard got == test else {
                caps.value = []
                return .readOnly("yazıldı \(test), okunan \(got)")
            }
            caps.value = [.limitNative80to100, .worksInSleep]
            return .works
        } catch {
            try? write(orig)
            caps.value = []
            return .readOnly("\(error)")
        }
    }

    private func write(_ v: Int) throws {
        do {
            if client.isEnabled() == false { _ = client.enable() }
            try client.setLimit(v)
        } catch {
            Log.error("native: PowerUI yazma hatası (\(error)), CFPreferences yoluna düşülüyor")
            try writeViaPreferences(v)
        }
    }

    private func writeViaPreferences(_ v: Int) throws {
        CFPreferencesSetAppValue("mclLimitValue" as CFString, v as CFNumber, Self.domain)
        CFPreferencesSetAppValue("MCLTempDisabledUntilDate" as CFString, nil, Self.domain)
        guard CFPreferencesAppSynchronize(Self.domain) else { throw PowerUIClient.Failure.refused("CFPreferences sync") }
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName("com.apple.smartcharging.defaultschanged" as CFString), nil, nil, true)
        Thread.sleep(forTimeInterval: 0.5)
        if (try? client.limit()) != v { throw PowerUIClient.Failure.refused("CFPreferences yolu uygulanmadı") }
    }

    public func apply(_ d: Decision) async throws {
        guard capabilities.contains(.limitNative80to100) else { return }
        let tempOff = client.state() == 3
        if d.forceFullCharge {
            if !tempOff {
                if dryRun { Log.info("dry-run: Şimdi Tam Şarj Et"); return }
                Log.info("native: Şimdi Tam Şarj Et (temporarilyDisableMCL) → \(client.temporarilyDisable())")
                weTempDisabled.value = true
                lastChangeAt.value = Date()
            }
            return
        }
        if tempOff && !dryRun {
            Log.info("native: MCL yeniden açılıyor → \(client.enable())")
            weTempDisabled.value = false
            lastChangeAt.value = Date()
        }
        guard let v = d.nativeLimit else { return }
        let current = currentLimit()
        if current == v && client.isEnabled() != false { lastApplied.value = v; return }
        if dryRun { if lastApplied.value != v { Log.info("dry-run: native limit \(current.map(String.init) ?? "?") → \(v)") }; lastApplied.value = v; return }
        try write(v)
        lastApplied.value = v
        lastChangeAt.value = Date()
        Log.info("native limit \(current.map(String.init) ?? "?") → \(v)")
    }

    public func adopt(_ r: ProbeResult) async {
        caps.value = r.works && client.isSupported ? [.limitNative80to100, .worksInSleep] : []
    }

    public func resetToSafeDefaults() async {
        guard capabilities.contains(.limitNative80to100) || client.isSupported else { return }
        let target = originalLimit.value.map { min(max(($0 + 4) / 5 * 5, 80), 100) } ?? 100
        if dryRun { Log.info("dry-run: native reset → \(target)"); return }
        if client.state() == 3 { _ = client.enable() }
        do { try write(target); Log.info("SafeReset: native limit → \(target)") }
        catch { Log.error("SafeReset native: \(error)") }
    }
}
