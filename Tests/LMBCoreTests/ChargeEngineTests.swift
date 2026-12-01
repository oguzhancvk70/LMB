import Foundation
import Testing
@testable import LMBCore

let t0 = Date(timeIntervalSince1970: 1_800_000_000)
let nativeCaps: Set<Capability> = [.limitNative80to100, .worksInSleep]
let legacyCaps: Set<Capability> = [.limitAny, .pauseCharging, .worksInSleep]
let adapterCaps: Set<Capability> = [.disableAdapter]
let allCaps: Set<Capability> = nativeCaps.union(adapterCaps).union([.led])

func snap(_ p: Int, at t: TimeInterval = 0, charging: Bool = false, plugged: Bool = true, temp: Double? = 25, lid: Bool = false) -> BatterySnapshot {
    BatterySnapshot(date: t0.addingTimeInterval(t), percent: p, isCharging: charging, externalConnected: plugged, temperatureC: temp, lidClosed: lid)
}

func run(_ s: BatterySnapshot, _ settings: Settings, _ st: RuntimeState,
         _ caps: Set<Capability>, _ ev: PowerEvent = .tick) -> (Decision, RuntimeState) {
    ChargeEngine.decide(snapshot: s, settings: settings, state: st, caps: caps, event: ev)
}
func run(_ s: BatterySnapshot, _ st: RuntimeState, _ caps: Set<Capability>, _ ev: PowerEvent = .tick) -> (Decision, RuntimeState) {
    run(s, Settings(), st, caps, ev)
}
func run(_ s: BatterySnapshot, _ settings: Settings = Settings(), caps: Set<Capability>) -> (Decision, RuntimeState) {
    run(s, settings, RuntimeState(), caps)
}

@Suite struct LimitTests {
    @Test func legacyBelowAndAboveLimit() {
        let (d1, _) = run(snap(70), caps: legacyCaps)
        #expect(d1.chargeInhibit == false)
        #expect(d1.mode == .charging)
        let (d2, _) = run(snap(80), caps: legacyCaps)
        #expect(d2.chargeInhibit == true)
        #expect(d2.mode == .holding)
        #expect(d2.verifyTarget == 80)
    }

    @Test func nativeRounding() {
        var s = Settings()
        for (lim, exp) in [(77, 80), (83, 85), (80, 80), (100, 100), (20, 80), (96, 100)] {
            s.chargeLimit = lim
            #expect(ChargeEngine.nativeValue(for: lim, settings: s, caps: nativeCaps) == exp)
        }
        s.chargeLimit = 77
        let (d, _) = run(snap(60), s, caps: nativeCaps)
        #expect(d.nativeLimit == 80)
        #expect(d.warnings.contains(.nativeRoundedUp))
        #expect(d.verifyTarget == 80)
    }

    @Test func experimentalBelow80OnlyWithCapability() {
        var s = Settings(); s.chargeLimit = 60; s.experimentalNativeBelow80 = true
        #expect(ChargeEngine.nativeValue(for: 60, settings: s, caps: nativeCaps) == 80)
        #expect(ChargeEngine.nativeValue(for: 60, settings: s, caps: nativeCaps.union([.nativeBelow80])) == 60)
    }

    @Test func limitDisabledMeans100() {
        var s = Settings(); s.limitEnabled = false
        let (d, _) = run(snap(90), s, caps: nativeCaps)
        #expect(d.nativeLimit == nil)
        #expect(d.verifyTarget == nil)
    }
}

@Suite struct SailingTests {
    @Test func hysteresis() {
        var st = RuntimeState()
        var d: Decision
        (d, st) = run(snap(80), st, legacyCaps); #expect(d.chargeInhibit == true)
        for p in [79, 78, 77, 76] {
            (d, st) = run(snap(p), st, legacyCaps)
            #expect(d.chargeInhibit == true, "p=\(p)")
            #expect(d.mode == .sailing)
        }
        (d, st) = run(snap(75), st, legacyCaps); #expect(d.chargeInhibit == false)
        (d, st) = run(snap(77), st, legacyCaps); #expect(d.chargeInhibit == false)
        (d, st) = run(snap(80), st, legacyCaps); #expect(d.chargeInhibit == true)
    }

    @Test func customGap() {
        var s = Settings(); s.sailingGap = 2
        var st = RuntimeState()
        var d: Decision
        (d, st) = run(snap(80), s, st, legacyCaps)
        (d, st) = run(snap(79), s, st, legacyCaps); #expect(d.chargeInhibit == true)
        (d, st) = run(snap(78), s, st, legacyCaps); #expect(d.chargeInhibit == false)
    }
}

@Suite struct HeatTests {
    @Test func pauseAndResume() {
        var st = RuntimeState()
        var d: Decision
        (d, st) = run(snap(60, temp: 36), st, legacyCaps); #expect(d.chargeInhibit == true); #expect(d.mode == .heatPaused)
        (d, st) = run(snap(60, temp: 34), st, legacyCaps); #expect(d.chargeInhibit == true)
        (d, st) = run(snap(60, temp: 32.9), st, legacyCaps); #expect(d.chargeInhibit == false); #expect(!st.heatPaused)
    }

    @Test func nativeOnlyHeatWarns() {
        let (d, st) = run(snap(72, temp: 40), caps: nativeCaps)
        #expect(st.heatPaused)
        #expect(d.nativeLimit == 80)
        #expect(d.warnings.contains(.heatNoStopMethod))
    }

    @Test func nativeHeatEffectiveAtStep() {
        var s = Settings(); s.chargeLimit = 95
        let (d, _) = run(snap(85, temp: 40), s, caps: nativeCaps)
        #expect(d.nativeLimit == 85)
        #expect(!d.warnings.contains(.heatNoStopMethod))
    }

    @Test func heatUsesAdapterWhenPrecise() {
        var s = Settings(); s.preciseMode = true
        let (d, _) = run(snap(72, temp: 40), s, caps: nativeCaps.union(adapterCaps))
        #expect(d.adapterEnabled == false)
        #expect(!d.warnings.contains(.heatNoStopMethod))
    }

    @Test func heatDisabled() {
        var s = Settings(); s.heatProtection = false
        let (_, st) = run(snap(60, temp: 44), s, caps: legacyCaps)
        #expect(!st.heatPaused)
    }
}

@Suite struct TopUpTests {
    @Test func startEndRestore() {
        var st = RuntimeState(); st.topUpUntil = t0.addingTimeInterval(12 * 3600)
        var d: Decision
        (d, st) = run(snap(80), st, nativeCaps)
        #expect(d.nativeLimit == 100); #expect(d.mode == .topUp); #expect(d.verifyTarget == nil)
        (d, st) = run(snap(100, at: 60), st, nativeCaps)
        #expect(st.topUpUntil == nil); #expect(d.nativeLimit == 80)
    }

    @Test func forceFullChargeFlag() {
        var st = RuntimeState(); st.topUpUntil = t0.addingTimeInterval(3600)
        #expect(run(snap(95), st, nativeCaps).0.forceFullCharge)
        #expect(!run(snap(95), RuntimeState(), nativeCaps).0.forceFullCharge)
        st.topUpUntil = nil; st.calibration = CalibrationState(step: .dischargeTo15, startedAt: t0)
        #expect(!run(snap(70), st, allCaps).0.forceFullCharge)
        st.calibration = CalibrationState(step: .holdFull1, startedAt: t0)
        #expect(!run(snap(100), st, allCaps).0.forceFullCharge)
        #expect(run(snap(99), st, allCaps).0.forceFullCharge)
    }

    @Test func timeout() {
        var st = RuntimeState(); st.topUpUntil = t0.addingTimeInterval(100)
        let (d, st2) = run(snap(90, at: 200), st, nativeCaps)
        #expect(st2.topUpUntil == nil); #expect(d.nativeLimit == 80)
    }

    @Test func persistsAcrossRestart() throws {
        var st = RuntimeState(); st.topUpUntil = t0.addingTimeInterval(3600)
        let data = try JSONEncoder().encode(st)
        let back = try JSONDecoder().decode(RuntimeState.self, from: data)
        let (d, _) = run(snap(85), back, nativeCaps)
        #expect(d.mode == .topUp)
    }
}

@Suite struct DischargeTests {
    @Test func reachesTarget() {
        var s = Settings(); s.chargeLimit = 60
        var st = RuntimeState(); st.dischargeActive = true
        var d: Decision
        (d, st) = run(snap(90), s, st, allCaps)
        #expect(d.adapterEnabled == false); #expect(d.mode == .discharging); #expect(d.led == .system)
        (d, st) = run(snap(60, at: 120), s, st, allCaps)
        #expect(!st.dischargeActive); #expect(d.adapterEnabled == true)
    }

    @Test func raisesNativeAboveSoCWhileCut() {
        var s = Settings(); s.chargeLimit = 60
        var st = RuntimeState(); st.dischargeActive = true
        var d: Decision
        (d, st) = run(snap(93), s, st, allCaps)
        #expect(d.adapterEnabled == false); #expect(d.nativeLimit == 95)
        (d, st) = run(snap(78, at: 3600), s, st, allCaps)
        #expect(d.nativeLimit == 80)
        (d, st) = run(snap(60, at: 7200), s, st, allCaps)
        #expect(d.adapterEnabled == true); #expect(d.nativeLimit == 80)
    }

    @Test func needsAdapterCapability() {
        var st = RuntimeState(); st.dischargeActive = true
        let (d, st2) = run(snap(90), st, nativeCaps)
        #expect(!st2.dischargeActive); #expect(d.warnings.contains(.dischargeNeedsAdapter))
    }

    @Test func adapterOnBeforeSleep() {
        var s = Settings(); s.chargeLimit = 60
        var st = RuntimeState(); st.dischargeActive = true
        var d: Decision
        (d, st) = run(snap(90), s, st, allCaps)
        #expect(d.adapterEnabled == false)
        (d, st) = run(snap(89, at: 10), s, st, allCaps, .willSleep)
        #expect(d.adapterEnabled == true); #expect(d.led == .system); #expect(d.mode == .sleeping)
        #expect(st.dischargeActive)
    }

    @Test func clamshellPauses() {
        var s = Settings(); s.chargeLimit = 60
        var st = RuntimeState(); st.dischargeActive = true
        let (d, _) = run(snap(90, lid: true), s, st, allCaps)
        #expect(d.adapterEnabled == true)
    }
}

@Suite struct ToggleTests {
    @Test func minToggleInterval() {
        var s = Settings(); s.chargeLimit = 60
        var st = RuntimeState(); st.dischargeActive = true
        var d: Decision
        (d, st) = run(snap(90), s, st, allCaps); #expect(d.adapterEnabled == false)
        st.dischargeActive = false
        (d, st) = run(snap(90, at: 30), s, st, allCaps)
        #expect(d.adapterEnabled == false); #expect(d.warnings.contains(.adapterToggleThrottled))
        (d, st) = run(snap(90, at: 70), s, st, allCaps)
        #expect(d.adapterEnabled == true)
        st.dischargeActive = true
        (d, st) = run(snap(90, at: 80), s, st, allCaps)
        #expect(d.adapterEnabled == true); #expect(d.warnings.contains(.adapterToggleThrottled))
        (d, st) = run(snap(90, at: 140), s, st, allCaps)
        #expect(d.adapterEnabled == false)
        (d, st) = run(snap(90, at: 150, plugged: false), s, st, allCaps)
        #expect(d.adapterEnabled == true)
    }

    @Test func preciseModeCycle() {
        var s = Settings(); s.chargeLimit = 77; s.preciseMode = true
        var st = RuntimeState()
        var d: Decision
        (d, st) = run(snap(77), s, st, allCaps); #expect(d.adapterEnabled == false); #expect(d.verifyTarget == 77)
        (d, st) = run(snap(73, at: 600), s, st, allCaps); #expect(d.adapterEnabled == false)
        (d, st) = run(snap(72, at: 1200), s, st, allCaps); #expect(d.adapterEnabled == true)
    }

    @Test func preciseModeUnusedWhenNativeExact() {
        var s = Settings(); s.chargeLimit = 80; s.preciseMode = true
        let (d, _) = run(snap(80), s, caps: allCaps)
        #expect(d.adapterEnabled == true)
    }
}

@Suite struct CalibrationTests {
    @Test func fullSequence() {
        var st = RuntimeState(); st.calibration = CalibrationState(startedAt: t0)
        var d: Decision
        var t: TimeInterval = 0
        (d, st) = run(snap(80, at: t), st, allCaps)
        #expect(d.nativeLimit == 100); #expect(st.calibration?.step == .chargeFull1); #expect(d.preventSleep)
        t += 60; (d, st) = run(snap(100, at: t), st, allCaps)
        #expect(st.calibration?.step == .holdFull1)
        for _ in 0..<60 { t += 60; (d, st) = run(snap(100, at: t), st, allCaps) }
        #expect(st.calibration?.step == .dischargeTo15)
        t += 60; (d, st) = run(snap(99, at: t), st, allCaps)
        #expect(d.adapterEnabled == false); #expect(d.mode == .calibrating)
        t += 60; (d, st) = run(snap(15, at: t), st, allCaps)
        #expect(st.calibration?.step == .chargeFull2); #expect(d.adapterEnabled == true)
        t += 60; (d, st) = run(snap(100, at: t), st, allCaps)
        #expect(st.calibration?.step == .holdFull2)
        for _ in 0..<61 { t += 60; (d, st) = run(snap(100, at: t), st, allCaps) }
        #expect(st.calibration == nil); #expect(st.lastCalibrationDate != nil); #expect(d.nativeLimit == 80)
    }

    @Test func sleepPausesHold() {
        var st = RuntimeState(); st.calibration = CalibrationState(step: .holdFull1, startedAt: t0)
        var d: Decision
        (d, st) = run(snap(100, at: 0), st, allCaps)
        (d, st) = run(snap(100, at: 60), st, allCaps, .willSleep)
        (d, st) = run(snap(100, at: 7200), st, allCaps, .didWake)
        #expect(st.calibration?.step == .holdFull1)
        #expect((st.calibration?.stepElapsed ?? 0) <= 60)
        _ = d
    }

    @Test func unplugHintWithoutAdapter() {
        var st = RuntimeState(); st.calibration = CalibrationState(step: .dischargeTo15, startedAt: t0)
        let (d, _) = run(snap(70), st, nativeCaps)
        #expect(d.warnings.contains(.unplugForCalibration))
    }
}

@Suite struct CapabilityTests {
    @Test func none() {
        let (d, _) = run(snap(90), caps: [])
        #expect(d.mode == .monitoring); #expect(d.nativeLimit == nil); #expect(d.chargeInhibit == nil)
        #expect(d.adapterEnabled == nil); #expect(d.warnings.contains(.noBackend)); #expect(d.verifyTarget == nil)
    }

    @Test func adapterOnlyWithoutPreciseDoesNothing() {
        let (d, _) = run(snap(90), caps: adapterCaps)
        #expect(d.adapterEnabled == true); #expect(d.verifyTarget == nil)
    }

    @Test func legacySleepInhibit() {
        var st = RuntimeState()
        var d: Decision
        (d, st) = run(snap(80), st, legacyCaps)
        (d, st) = run(snap(80), st, legacyCaps, .willSleep)
        #expect(d.chargeInhibit == true)
        var s = Settings(); s.stopChargingInSleep = false
        (d, _) = run(snap(80), s, st, legacyCaps, .willSleep)
        #expect(d.chargeInhibit == false)
    }

    @Test func preventSleepBelowLimit() {
        var s = Settings(); s.preventSleepBelowLimit = true
        #expect(run(snap(60), s, caps: legacyCaps).0.preventSleep)
        #expect(!run(snap(60), s, caps: nativeCaps).0.preventSleep)
    }
}

@Suite struct LEDTests {
    @Test func greenAtLimit() {
        var s = Settings(); s.ledMode = .greenAtLimit
        #expect(run(snap(80), s, caps: allCaps).0.led == .green)
        #expect(run(snap(60), s, caps: allCaps).0.led == .orange)
        #expect(run(snap(60, plugged: false), s, caps: allCaps).0.led == .system)
        #expect(run(snap(80), s, caps: nativeCaps).0.led == .system)
        s.ledMode = .off
        #expect(run(snap(60), s, caps: allCaps).0.led == .off)
    }
}

@Suite struct VerifierTests {
    @Test func fiveMinuteRule() {
        var vs = VerifierState()
        var r: Verifier.Result
        (r, vs) = Verifier.evaluate(snapshot: snap(84, charging: true), verifyTarget: 80, nativeOnly: false, state: vs)
        #expect(r.status == .ok)
        (r, vs) = Verifier.evaluate(snapshot: snap(85, at: 240, charging: true), verifyTarget: 80, nativeOnly: false, state: vs)
        #expect(r.status == .ok)
        (r, vs) = Verifier.evaluate(snapshot: snap(86, at: 301, charging: true), verifyTarget: 80, nativeOnly: false, state: vs)
        #expect(r.status == .limitNotEnforced); #expect(r.notify); #expect(r.reprobe)
        (r, vs) = Verifier.evaluate(snapshot: snap(87, at: 400, charging: true), verifyTarget: 80, nativeOnly: false, state: vs)
        #expect(r.status == .limitNotEnforced); #expect(!r.notify); #expect(!r.reprobe)
        (r, vs) = Verifier.evaluate(snapshot: snap(87, at: 500, charging: false), verifyTarget: 80, nativeOnly: false, state: vs)
        #expect(r.status == .ok)
    }

    @Test func withinTolerance() {
        let (r, _) = Verifier.evaluate(snapshot: snap(83, charging: true), verifyTarget: 80, nativeOnly: false, state: VerifierState())
        #expect(r.status == .ok)
    }

    @Test func appleCalibrationOncePerWeek() {
        var vs = VerifierState()
        var r: Verifier.Result
        (r, vs) = Verifier.evaluate(snapshot: snap(90, charging: true), verifyTarget: 80, nativeOnly: true, state: vs)
        (r, vs) = Verifier.evaluate(snapshot: snap(95, at: 400, charging: true), verifyTarget: 80, nativeOnly: true, state: vs)
        #expect(r.status == .appleCalibrationSuspected)
        (r, vs) = Verifier.evaluate(snapshot: snap(80, at: 3000, charging: false), verifyTarget: 80, nativeOnly: true, state: vs)
        (r, vs) = Verifier.evaluate(snapshot: snap(90, at: 86400, charging: true), verifyTarget: 80, nativeOnly: true, state: vs)
        (r, vs) = Verifier.evaluate(snapshot: snap(92, at: 86400 + 400, charging: true), verifyTarget: 80, nativeOnly: true, state: vs)
        #expect(r.status == .limitNotEnforced)
    }

    @Test func appleCalibrationTooLong() {
        var vs = VerifierState()
        var r: Verifier.Result
        (r, vs) = Verifier.evaluate(snapshot: snap(90, charging: true), verifyTarget: 80, nativeOnly: true, state: vs)
        (r, vs) = Verifier.evaluate(snapshot: snap(95, at: 4 * 3600, charging: true), verifyTarget: 80, nativeOnly: true, state: vs)
        #expect(r.status == .limitNotEnforced)
    }
}

@Suite struct SettingsTests {
    @Test func decodesPartialJSON() throws {
        let s = try JSONDecoder().decode(Settings.self, from: Data(#"{"chargeLimit": 70}"#.utf8))
        #expect(s.chargeLimit == 70); #expect(s.sailingGap == 5)
    }

    @Test func clamps() {
        var s = Settings(); s.chargeLimit = 5; s.sailingGap = 50; s.heatThreshold = 99
        let c = s.clamped()
        #expect(c.chargeLimit == 20); #expect(c.sailingGap == 10); #expect(c.heatThreshold == 45)
    }
}

@Suite struct SchedulerTests {
    var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/Istanbul")!; return c }

    func date(_ s: String) -> Date {
        let f = DateFormatter(); f.timeZone = cal.timeZone; f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)!
    }

    @Test func runsInWindowAndOnce() {
        var r = ScheduleRule(action: .topUp, repeatRule: .weekly(weekday: 6), hour: 7, minute: 0)
        r.lastRun = date("2026-11-20 07:00")
        let (rules, res) = Scheduler.check([r], now: date("2026-11-27 07:02"), calendar: cal)
        #expect(res.count == 1); #expect(res.first?.1 == .run)
        let (_, res2) = Scheduler.check(rules, now: date("2026-11-27 07:03"), calendar: cal)
        #expect(res2.isEmpty)
    }

    @Test func missedWhenLate() {
        var r = ScheduleRule(action: .calibration, repeatRule: .monthly(day: 1), hour: 9, minute: 0)
        r.lastRun = date("2026-11-01 09:00")
        let (rules, res) = Scheduler.check([r], now: date("2026-12-01 13:00"), calendar: cal)
        #expect(res.first?.1 == .missed); #expect(rules[0].missed)
    }

    @Test func newRuleDoesNotFireForPast() {
        let r = ScheduleRule(action: .topUp, repeatRule: .weekly(weekday: 2), hour: 7, minute: 0)
        let (rules, res) = Scheduler.check([r], now: date("2026-12-01 13:00"), calendar: cal)
        #expect(res.isEmpty); #expect(rules[0].lastRun != nil)
    }
}
