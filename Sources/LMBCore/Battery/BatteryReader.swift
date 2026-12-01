import Foundation
import IOKit

public enum BatteryReader {
    public static func properties() -> [String: Any] {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return [:] }
        defer { IOObjectRelease(svc) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return [:] }
        return dict
    }

    public static func lidClosed() -> Bool {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard svc != 0 else { return false }
        defer { IOObjectRelease(svc) }
        let v = IORegistryEntryCreateCFProperty(svc, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)
        return (v?.takeRetainedValue() as? Bool) ?? false
    }

    static func int(_ d: [String: Any], _ k: String) -> Int? {
        if let n = d[k] as? NSNumber { return n.intValue }
        return nil
    }

    static func signed(_ d: [String: Any], _ k: String) -> Int? {
        guard let n = d[k] as? NSNumber else { return nil }
        return Int(Int64(bitPattern: n.uint64Value))
    }

    // CHIE ile adaptör kesikken ExternalConnected false olur; AdapterDetails fiziksel bağlantıyı gösterir
    static func adapterPresent(_ ad: [String: Any]) -> Bool {
        guard let w = int(ad, "Watts"), w > 0, let fam = ad["FamilyCode"] as? NSNumber, fam.uint64Value != 0 else { return false }
        return ad["Name"] != nil || ad["AdapterID"] != nil
    }

    public static func snapshot(now: Date = Date(), temperatureOverride: Double? = nil) -> BatterySnapshot? {
        let p = properties()
        guard !p.isEmpty, let pct = int(p, "CurrentCapacity") else { return nil }
        let bd = p["BatteryData"] as? [String: Any] ?? [:]
        let ad = p["AdapterDetails"] as? [String: Any] ?? [:]
        let tel = p["PowerTelemetryData"] as? [String: Any] ?? [:]
        let rawCur = int(p, "AppleRawCurrentCapacity") ?? int(bd, "AppleRawCurrentCapacity")
        let rawMax = int(p, "AppleRawMaxCapacity") ?? int(bd, "AppleRawMaxCapacity")
        var temp: Double? = temperatureOverride
        if temp == nil, let t = int(p, "Temperature") ?? int(p, "VirtualTemperature"), t > 0 { temp = Double(t) / 100 }
        let hw: Double? = (rawCur != nil && (rawMax ?? 0) > 0) ? Double(rawCur!) / Double(rawMax!) * 100 : nil
        return BatterySnapshot(
            date: now, percent: pct, hardwarePercent: hw,
            isCharging: (p["IsCharging"] as? Bool) ?? false,
            externalConnected: ((p["ExternalConnected"] as? Bool) ?? false) || adapterPresent(ad),
            fullyCharged: (p["FullyCharged"] as? Bool) ?? false,
            temperatureC: temp,
            voltageMV: int(p, "Voltage"),
            amperageMA: signed(p, "InstantAmperage") ?? signed(p, "Amperage"),
            cycleCount: int(p, "CycleCount"),
            rawMaxCapacity: rawMax,
            designCapacity: int(p, "DesignCapacity") ?? int(bd, "DesignCapacity"),
            adapterWatts: int(ad, "Watts"),
            adapterName: ad["Name"] as? String,
            systemPowerW: int(tel, "SystemPowerIn").map { Double($0) / 1000 },
            lidClosed: lidClosed())
    }
}
