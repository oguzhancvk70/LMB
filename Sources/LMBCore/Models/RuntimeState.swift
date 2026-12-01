import Foundation

public enum CalibrationStep: Int, Codable, Sendable, CaseIterable {
    case chargeFull1 = 1, holdFull1, dischargeTo15, chargeFull2, holdFull2

    public var title: String {
        switch self {
        case .chargeFull1: return "1/5 · %100'e şarj"
        case .holdFull1: return "2/5 · %100'de 1 saat bekle"
        case .dischargeTo15: return "3/5 · %15'e boşalt"
        case .chargeFull2: return "4/5 · %100'e şarj"
        case .holdFull2: return "5/5 · %100'de 1 saat bekle"
        }
    }
}

public struct CalibrationState: Codable, Sendable, Equatable {
    public var step: CalibrationStep
    public var stepElapsed: TimeInterval
    public var startedAt: Date

    public init(step: CalibrationStep = .chargeFull1, stepElapsed: TimeInterval = 0, startedAt: Date) {
        self.step = step; self.stepElapsed = stepElapsed; self.startedAt = startedAt
    }

    public var progress: Double {
        let hold = 3600.0
        let inStep: Double = (step == .holdFull1 || step == .holdFull2) ? min(stepElapsed / hold, 1) : 0
        return (Double(step.rawValue - 1) + inStep) / Double(CalibrationStep.allCases.count)
    }
}

public struct RuntimeState: Codable, Sendable, Equatable {
    public var topUpUntil: Date?
    public var calibration: CalibrationState?
    public var dischargeActive = false
    public var originalNativeLimit: Int?
    public var lastOSBuild: String?
    public var lastProbe: [String: ProbeResult] = [:]
    public var lastProbeDate: Date?
    public var lastCalibrationDate: Date?
    public var lastCalibrationReminder: Date?
    public var sailingHolding = false
    public var heatPaused = false
    public var adapterEnabled = true
    public var lastAdapterToggle: Date?
    public var lastTick: Date?
    public var verifier = VerifierState()

    public init() {}
}

public struct VerifierState: Codable, Sendable, Equatable {
    public var violationSince: Date?
    public var alarmed = false
    public var reprobed = false
    public var lastAppleCalibration: Date?
    public init() {}
}

public enum VerifierStatus: String, Codable, Sendable {
    case ok, limitNotEnforced, appleCalibrationSuspected
}
