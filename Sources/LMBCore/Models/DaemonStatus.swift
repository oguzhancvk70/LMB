import Foundation

public struct BackendStatus: Codable, Sendable, Identifiable {
    public var id: BackendID
    public var probe: ProbeResult
    public var active: Bool
    public var detail: String
    public init(id: BackendID, probe: ProbeResult, active: Bool, detail: String) {
        self.id = id; self.probe = probe; self.active = active; self.detail = detail
    }
}

public struct DaemonStatus: Codable, Sendable {
    public var version: String
    public var osVersion: String
    public var osBuild: String
    public var dryRun: Bool
    public var snapshot: BatterySnapshot?
    public var settings: Settings
    public var runtime: RuntimeState
    public var decision: Decision?
    public var backends: [BackendStatus]
    public var capabilities: [Capability]
    public var verifier: VerifierStatus
    public var nativeLimitNow: Int?
    public var optimizedChargingOn: Bool?
    public var smcValues: [String: String]
    public var startedAt: Date
    public var events: [DaemonEvent] = []

    public init(version: String, osVersion: String, osBuild: String, dryRun: Bool, snapshot: BatterySnapshot?,
                settings: Settings, runtime: RuntimeState, decision: Decision?, backends: [BackendStatus],
                capabilities: [Capability], verifier: VerifierStatus, nativeLimitNow: Int?,
                optimizedChargingOn: Bool?, smcValues: [String: String], startedAt: Date) {
        self.version = version; self.osVersion = osVersion; self.osBuild = osBuild; self.dryRun = dryRun
        self.snapshot = snapshot; self.settings = settings; self.runtime = runtime; self.decision = decision
        self.backends = backends; self.capabilities = capabilities; self.verifier = verifier
        self.nativeLimitNow = nativeLimitNow; self.optimizedChargingOn = optimizedChargingOn
        self.smcValues = smcValues; self.startedAt = startedAt
    }
}
