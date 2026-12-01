import Foundation

public enum BackendID: String, Codable, Sendable, CaseIterable {
    case native, legacySMC, adapterCutoff, led
}

public enum Capability: String, Codable, Sendable, Hashable {
    case limitAny, limitNative80to100, nativeBelow80, pauseCharging, disableAdapter, worksInSleep, led
}

public enum ProbeResult: Codable, Sendable, Equatable {
    case works, readOnly(String), unavailable(String)

    public var works: Bool { if case .works = self { return true }; return false }
    public var label: String {
        switch self {
        case .works: return "✅ çalışıyor"
        case .readOnly(let r): return "⚠️ salt okunur: \(r)"
        case .unavailable(let r): return "❌ yok: \(r)"
        }
    }
}

public enum LEDState: String, Codable, Sendable {
    case system, off, green, orange
}

public enum LEDMode: String, Codable, Sendable, CaseIterable {
    case auto, greenAtLimit, off
}

public enum Mode: String, Codable, Sendable {
    case monitoring, charging, holding, sailing, topUp, discharging, calibrating, heatPaused, onBattery, sleeping
}

public enum EngineWarning: String, Codable, Sendable, Hashable {
    case heatNoStopMethod
    case unplugForCalibration
    case nativeRoundedUp
    case noBackend
    case dischargeNeedsAdapter
    case adapterToggleThrottled
}

public enum PowerEvent: String, Codable, Sendable {
    case tick, willSleep, didWake
}
