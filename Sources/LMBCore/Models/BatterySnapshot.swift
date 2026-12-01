import Foundation

public struct BatterySnapshot: Codable, Sendable, Equatable {
    public var date: Date
    public var percent: Int
    public var hardwarePercent: Double?
    public var isCharging: Bool
    public var externalConnected: Bool
    public var fullyCharged: Bool
    public var temperatureC: Double?
    public var voltageMV: Int?
    public var amperageMA: Int?
    public var cycleCount: Int?
    public var rawMaxCapacity: Int?
    public var designCapacity: Int?
    public var adapterWatts: Int?
    public var adapterName: String?
    public var systemPowerW: Double?
    public var lidClosed: Bool

    public init(date: Date = Date(), percent: Int, hardwarePercent: Double? = nil, isCharging: Bool,
                externalConnected: Bool, fullyCharged: Bool = false, temperatureC: Double? = nil,
                voltageMV: Int? = nil, amperageMA: Int? = nil, cycleCount: Int? = nil,
                rawMaxCapacity: Int? = nil, designCapacity: Int? = nil, adapterWatts: Int? = nil,
                adapterName: String? = nil, systemPowerW: Double? = nil, lidClosed: Bool = false) {
        self.date = date; self.percent = percent; self.hardwarePercent = hardwarePercent
        self.isCharging = isCharging; self.externalConnected = externalConnected
        self.fullyCharged = fullyCharged; self.temperatureC = temperatureC
        self.voltageMV = voltageMV; self.amperageMA = amperageMA; self.cycleCount = cycleCount
        self.rawMaxCapacity = rawMaxCapacity; self.designCapacity = designCapacity
        self.adapterWatts = adapterWatts; self.adapterName = adapterName
        self.systemPowerW = systemPowerW; self.lidClosed = lidClosed
    }

    public var batteryPowerW: Double? {
        guard let v = voltageMV, let a = amperageMA else { return nil }
        return Double(v) * Double(a) / 1_000_000
    }

    public var healthPercent: Double? {
        guard let m = rawMaxCapacity, let d = designCapacity, d > 0 else { return nil }
        return Double(m) / Double(d) * 100
    }
}
