import Foundation

public struct Decision: Codable, Sendable, Equatable {
    public var target: Int
    public var nativeLimit: Int?
    public var chargeInhibit: Bool?
    public var adapterEnabled: Bool?
    public var led: LEDState
    public var mode: Mode
    public var reason: String
    public var warnings: [EngineWarning]
    public var verifyTarget: Int?
    public var preventSleep: Bool
    public var forceFullCharge: Bool = false
}

public enum ChargeEngine {
    public static let minToggleInterval: TimeInterval = 60
    public static let holdDuration: TimeInterval = 3600
    public static let calibrationLow = 15

    public static func nativeValue(for target: Int, settings: Settings, caps: Set<Capability>) -> Int {
        if settings.experimentalNativeBelow80 && caps.contains(.nativeBelow80) { return min(max(target, 20), 100) }
        let up = Int((Double(target) / 5).rounded(.up)) * 5
        return min(100, max(80, up))
    }

    public static func decide(snapshot s: BatterySnapshot, settings rawSettings: Settings, state: RuntimeState,
                              caps: Set<Capability>, event: PowerEvent = .tick) -> (Decision, RuntimeState) {
        let settings = rawSettings.clamped()
        var st = state
        let now = s.date
        let dt: TimeInterval = event == .didWake ? 0 : st.lastTick.map { min(max(now.timeIntervalSince($0), 0), 120) } ?? 0
        st.lastTick = now
        let sleeping = event == .willSleep
        let hasNative = caps.contains(.limitNative80to100)
        let hasLegacy = caps.contains(.pauseCharging)
        let hasAdapter = caps.contains(.disableAdapter)
        var warnings: [EngineWarning] = []

        // top up bitişi
        if let u = st.topUpUntil, now >= u || s.percent >= 100 { st.topUpUntil = nil }

        // hedef ve kalibrasyon
        var target = settings.limitEnabled ? settings.chargeLimit : 100
        var dischargeWanted = false
        if var cal = st.calibration {
            if !sleeping { cal.stepElapsed += dt }
            switch cal.step {
            case .chargeFull1, .chargeFull2:
                target = 100
                if s.percent >= 100 { cal.step = cal.step == .chargeFull1 ? .holdFull1 : .holdFull2; cal.stepElapsed = 0 }
            case .holdFull1, .holdFull2:
                target = 100
            case .dischargeTo15:
                target = calibrationLow
                if s.percent <= calibrationLow { cal.step = .chargeFull2; cal.stepElapsed = 0; target = 100 }
                else {
                    dischargeWanted = true
                    if !hasAdapter && s.externalConnected { warnings.append(.unplugForCalibration) }
                }
            }
            if (cal.step == .holdFull1 || cal.step == .holdFull2) && cal.stepElapsed >= holdDuration {
                if cal.step == .holdFull1 { cal.step = .dischargeTo15; cal.stepElapsed = 0; target = calibrationLow; dischargeWanted = s.percent > calibrationLow }
                else { st.calibration = nil; st.lastCalibrationDate = now; target = settings.chargeLimit }
            }
            if st.calibration != nil { st.calibration = cal }
        } else if st.topUpUntil != nil {
            target = 100
        }

        // manuel deşarj
        if st.dischargeActive {
            if s.percent <= target { st.dischargeActive = false }
            else if !hasAdapter { st.dischargeActive = false; warnings.append(.dischargeNeedsAdapter) }
            else { dischargeWanted = true }
        }

        // ısı koruması
        if settings.heatProtection, let t = s.temperatureC {
            if t >= Double(settings.heatThreshold) { st.heatPaused = true }
            else if t < Double(settings.heatThreshold - 2) { st.heatPaused = false }
        } else if !settings.heatProtection {
            st.heatPaused = false
        }

        // sailing histerezisi
        if s.percent >= target { st.sailingHolding = true }
        else if s.percent <= target - settings.sailingGap || target == 100 { st.sailingHolding = false }
        let wantStop = st.sailingHolding

        // native limit
        let normalNative = nativeValue(for: target, settings: settings, caps: caps)
        let managed = settings.limitEnabled || st.topUpUntil != nil || st.calibration != nil
        var nativeLimit: Int? = hasNative && managed ? normalNative : nil
        var nativeStopsHeat = false
        if hasNative && managed && st.heatPaused {
            let h = min(normalNative, nativeValue(for: s.percent, settings: settings, caps: caps))
            nativeLimit = h
            nativeStopsHeat = h <= s.percent
        }
        let adapterForLimit = hasAdapter && settings.preciseMode && !hasLegacy && (!hasNative || normalNative != target)
        if hasNative && !hasLegacy && !adapterForLimit && normalNative != target && settings.limitEnabled
            && st.calibration == nil && st.topUpUntil == nil { warnings.append(.nativeRoundedUp) }

        // legacy inhibit
        var chargeInhibit: Bool? = nil
        if hasLegacy {
            chargeInhibit = sleeping ? (settings.stopChargingInSleep && (wantStop || st.heatPaused)) : (wantStop || st.heatPaused || dischargeWanted)
        }

        // adaptör
        var adapterOn = true
        var forcedSafe = !s.externalConnected || sleeping || s.lidClosed
        if hasAdapter && !forcedSafe {
            if dischargeWanted { adapterOn = false }
            else if adapterForLimit && wantStop && target < 100 { adapterOn = false }
            else if st.heatPaused && !hasLegacy && !nativeStopsHeat && settings.preciseMode { adapterOn = false }
        }
        if !hasAdapter { forcedSafe = true }
        if st.heatPaused && s.externalConnected && !hasLegacy && !nativeStopsHeat && adapterOn && !sleeping {
            warnings.append(.heatNoStopMethod)
        }
        if hasAdapter && adapterOn != st.adapterEnabled {
            let throttled = !forcedSafe && st.lastAdapterToggle.map { now.timeIntervalSince($0) < minToggleInterval } == true
            if throttled { adapterOn = st.adapterEnabled; warnings.append(.adapterToggleThrottled) }
            else { st.adapterEnabled = adapterOn; st.lastAdapterToggle = now }
        }
        let discharging = dischargeWanted && !adapterOn

        // firmware, pil Apple limitinin üstündeyken CHIE'yi yok sayar → kesme sırasında limit ≥ pil
        if hasNative && hasAdapter && !adapterOn {
            nativeLimit = max(nativeLimit ?? 0, nativeValue(for: s.percent, settings: settings, caps: caps))
        }

        // mod
        let mode: Mode
        if sleeping { mode = .sleeping }
        else if !s.externalConnected { mode = .onBattery }
        else if st.calibration != nil { mode = .calibrating }
        else if discharging { mode = .discharging }
        else if st.heatPaused { mode = .heatPaused }
        else if st.topUpUntil != nil { mode = .topUp }
        else if caps.isDisjoint(with: [.limitNative80to100, .pauseCharging, .disableAdapter, .limitAny]) { mode = .monitoring }
        else if wantStop { mode = s.percent >= target ? .holding : .sailing }
        else { mode = .charging }

        // LED
        var led: LEDState = .system
        if caps.contains(.led) && !sleeping {
            switch settings.ledMode {
            case .auto: led = .system
            case .off: led = s.externalConnected ? .off : .system
            case .greenAtLimit:
                if !s.externalConnected { led = .system }
                else if discharging { led = .off }
                else if wantStop || st.heatPaused { led = .green }
                else { led = .orange }
            }
        }

        // doğrulama hedefi
        var verifyTarget: Int? = nil
        if s.externalConnected && !sleeping && settings.limitEnabled && st.topUpUntil == nil && st.calibration == nil {
            if hasLegacy || adapterForLimit { verifyTarget = target }
            else if let n = nativeLimit, hasNative { verifyTarget = max(n, normalNative) }
        }
        if caps.isEmpty { warnings.append(.noBackend) }

        let preventSleep = st.calibration != nil
            || (settings.preventSleepBelowLimit && hasLegacy && s.externalConnected && !wantStop && s.percent < target)

        let forceFull: Bool = {
            if st.topUpUntil != nil && st.calibration == nil { return true }
            guard let c = st.calibration else { return false }
            return c.step != .dischargeTo15
        }()

        var d = Decision(target: target, nativeLimit: nativeLimit, chargeInhibit: chargeInhibit,
                         adapterEnabled: hasAdapter ? adapterOn : nil, led: led, mode: mode,
                         reason: reason(mode: mode, target: target, nativeLimit: nativeLimit, adapterOn: adapterOn, cal: st.calibration),
                         warnings: warnings, verifyTarget: verifyTarget, preventSleep: preventSleep)
        d.forceFullCharge = forceFull && hasNative && s.percent < 100
        return (d, st)
    }

    static func reason(mode: Mode, target: Int, nativeLimit: Int?, adapterOn: Bool, cal: CalibrationState?) -> String {
        let src = adapterOn ? "Adaptörden çalışıyor" : "Pilden çalışıyor"
        switch mode {
        case .sleeping: return "Uyku: adaptör açık, güvenli durum"
        case .onBattery: return "Pilden çalışıyor (fiş takılı değil)"
        case .calibrating: return "Kalibrasyon \(cal?.step.title ?? "")"
        case .discharging: return "%\(target)'e boşaltılıyor · \(src)"
        case .heatPaused: return "Isı koruması: şarj duraklatıldı"
        case .topUp: return "%100'e dolduruluyor"
        case .monitoring: return "İzleme modu: şarj kontrolü yok"
        case .holding: return "%\(target)'de tutuluyor · \(src)"
        case .sailing: return "Sailing: %\(target) altına süzülüyor · \(src)"
        case .charging: return "%\(target)'e şarj oluyor"
        }
    }
}
