import Foundation

public enum Verifier {
    public static let tolerance = 3
    public static let grace: TimeInterval = 5 * 60
    public static let appleCalWindow: TimeInterval = 7 * 24 * 3600
    public static let appleCalMaxDuration: TimeInterval = 3 * 3600

    public struct Result: Sendable, Equatable {
        public var status: VerifierStatus
        public var notify: Bool
        public var reprobe: Bool
        public init(status: VerifierStatus, notify: Bool, reprobe: Bool) { self.status = status; self.notify = notify; self.reprobe = reprobe }
    }

    public static func evaluate(snapshot s: BatterySnapshot, verifyTarget: Int?, nativeOnly: Bool,
                                state: VerifierState) -> (Result, VerifierState) {
        var st = state
        let now = s.date
        guard let t = verifyTarget, s.isCharging, s.percent > t + tolerance else {
            st.violationSince = nil
            st.alarmed = false
            st.reprobed = false
            return (Result(status: .ok, notify: false, reprobe: false), st)
        }
        let since = st.violationSince ?? now
        st.violationSince = since
        let elapsed = now.timeIntervalSince(since)
        guard elapsed >= grace else { return (Result(status: .ok, notify: false, reprobe: false), st) }

        if nativeOnly && elapsed < appleCalMaxDuration {
            let recent = st.lastAppleCalibration.map { since.timeIntervalSince($0) < appleCalWindow } ?? false
            if !recent || st.lastAppleCalibration == since {
                st.lastAppleCalibration = since
                return (Result(status: .appleCalibrationSuspected, notify: false, reprobe: false), st)
            }
        }
        let notify = !st.alarmed
        let reprobe = !st.reprobed
        st.alarmed = true
        st.reprobed = true
        return (Result(status: .limitNotEnforced, notify: notify, reprobe: reprobe), st)
    }
}
