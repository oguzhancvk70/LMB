import Foundation
import IOKit.ps
import LMBCore

public protocol ChargeBackend: Sendable {
    var id: BackendID { get }
    func probe() async -> ProbeResult
    var capabilities: Set<Capability> { get }
    func apply(_ d: Decision) async throws
    func resetToSafeDefaults() async
    func adopt(_ r: ProbeResult) async
}

public final class Locked<T>: @unchecked Sendable {
    private var v: T
    private let l = NSLock()
    public init(_ v: T) { self.v = v }
    public var value: T { get { l.withLock { v } } set { l.withLock { v = newValue } } }
}

enum PowerSource {
    static func onAC() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let t = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return true }
        return (t as String) == kIOPMACPowerKey
    }
}

func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02x", $0) }.joined() }
