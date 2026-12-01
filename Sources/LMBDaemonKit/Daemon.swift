import Foundation
import LMBCore

public actor Daemon {
    public let dryRun: Bool
    let store: ConfigStore
    var config: StoredConfig
    let history: HistoryStore
    let native: NativeLimitBackend
    let legacy = LegacySMCBackend()
    let adapter = AdapterCutoffBackend()
    let led = LEDController()
    let backends: [ChargeBackend]
    let assertion = SleepAssertion()
    var probeResults: [BackendID: ProbeResult] = [:]
    var lastDecision: Decision?
    var lastSnapshot: BatterySnapshot?
    var verifierStatus: VerifierStatus = .ok
    var events: [DaemonEvent] = []
    var nextEventID = 1
    var lastHistory = Date.distantPast
    var lastPrune = Date.distantPast
    var forceVerifyFail = false
    var probing = false
    var smcValues: [String: String] = [:]
    var lastWarnings: Set<EngineWarning> = []
    let startedAt = Date()
    public let osBuild: String
    public let osVersion: String

    public init(dryRun: Bool) {
        self.dryRun = dryRun
        store = ConfigStore(path: dryRun ? LMB.supportDir + "/config.dryrun.json" : LMB.configPath)
        config = store.load()
        history = HistoryStore()
        native = NativeLimitBackend(dryRun: dryRun)
        backends = [native, legacy, adapter, led]
        osBuild = Daemon.sysctl("kern.osversion")
        let v = ProcessInfo.processInfo.operatingSystemVersion
        osVersion = "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    static func sysctl(_ name: String) -> String {
        var size = 0
        sysctlbyname(name, nil, &size, nil, 0)
        var buf = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname(name, &buf, &size, nil, 0)
        return String(decoding: buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    func event(_ kind: DaemonEvent.Kind, _ msg: String) {
        events.append(DaemonEvent(id: nextEventID, date: Date(), kind: kind, message: msg))
        nextEventID += 1
        if events.count > 50 { events.removeFirst(events.count - 50) }
        Log.info("olay[\(kind.rawValue)]: \(msg)")
    }

    // açılış
    public func start() async {
        await SMC.shared.setDryRun(dryRun)
        let fm = FileManager.default
        if !dryRun && fm.fileExists(atPath: LMB.dirtyPath) {
            Log.error("önceki oturum kirli kapanmış → SafeReset")
            native.originalLimit.value = config.runtime.originalNativeLimit
            await SafeReset.run(backends: backends, assertion: assertion)
        }
        if !dryRun { fm.createFile(atPath: LMB.dirtyPath, contents: Data()) }

        if config.runtime.originalNativeLimit == nil {
            let cur = native.enabled == true ? native.currentLimit() : 100
            config.runtime.originalNativeLimit = cur ?? 100
            Log.info("originalNativeLimit = \(config.runtime.originalNativeLimit!)")
        }
        native.originalLimit.value = config.runtime.originalNativeLimit

        let previous = config.runtime.lastOSBuild
        if previous != osBuild || config.runtime.lastProbe.isEmpty {
            _ = await probe()
            if let previous, previous != osBuild {
                let summary = probeResults.sorted { $0.key.rawValue < $1.key.rawValue }
                    .map { "\($0.key.rawValue): \($0.value.works ? "✅" : "❌")" }.joined(separator: " ")
                event(.osChanged, "macOS \(osVersion) (\(osBuild)) tespit edildi — backend'ler yeniden test edildi: \(summary)")
            }
            config.runtime.lastOSBuild = osBuild
        } else {
            for b in backends {
                let r = config.runtime.lastProbe[b.id.rawValue] ?? .unavailable("kayıt yok")
                probeResults[b.id] = r
                await b.adopt(r)
            }
        }
        store.save(config)
        Log.info("lmbd \(LMB.version) başladı (dry-run: \(dryRun)), macOS \(osVersion) \(osBuild)")
        await tick(.tick)
    }

    public func shutdown() async {
        Log.info("kapanıyor → SafeReset")
        await SafeReset.run(backends: backends, assertion: assertion)
        store.save(config)
        if !dryRun { unlink(LMB.dirtyPath) }
    }

    // probe
    public func probe() async -> [BackendID: ProbeResult] {
        Log.info("probe başladı")
        probing = true
        defer { probing = false }
        let soc = BatteryReader.snapshot()?.percent ?? 0
        for b in backends {
            var restore: Int?
            if b.id == .adapterCutoff, !dryRun, native.capabilities.contains(.limitNative80to100),
               let cur = native.currentLimit(), cur < soc {
                let up = ChargeEngine.nativeValue(for: soc, settings: Settings(), caps: native.capabilities)
                if (try? PowerUIClient.shared.setLimit(up)) != nil { restore = cur; try? await Task.sleep(for: .seconds(1)) }
            }
            let r = await b.probe()
            if let restore { try? PowerUIClient.shared.setLimit(restore) }
            probeResults[b.id] = r
            config.runtime.lastProbe[b.id.rawValue] = r
            Log.info("probe \(b.id.rawValue): \(r.label)")
        }
        config.runtime.lastProbeDate = Date()
        store.save(config)
        event(.probeResult, probeResults.sorted { $0.key.rawValue < $1.key.rawValue }
            .map { "\($0.key.rawValue) \($0.value.works ? "✅" : "❌")" }.joined(separator: ", "))
        return probeResults
    }

    var capabilities: Set<Capability> { backends.reduce(into: Set<Capability>()) { $0.formUnion($1.capabilities) } }

    func readTemperature() async -> Double? {
        if let v = try? await SMC.shared.read("TB0T"), v.bytes.count == 4 {
            let bits = UInt32(v.bytes[0]) | UInt32(v.bytes[1]) << 8 | UInt32(v.bytes[2]) << 16 | UInt32(v.bytes[3]) << 24
            let f = Double(Float(bitPattern: bits))
            if f > 0 && f < 100 { return f }
        }
        if let v = try? await SMC.shared.read("B0AT"), v.bytes.count == 2 {
            let dk = Double(UInt16(v.bytes[0]) | UInt16(v.bytes[1]) << 8)
            if dk > 2000 { return dk / 10 - 273.15 }
        }
        return nil
    }

    func refreshSMCValues() async {
        var out: [String: String] = [:]
        for k in ["CHIE", "ACLC", "CHTE", "CH0B", "CH0C", "TB0T", "B0AT"] {
            do { out[k] = try await SMC.shared.read(k).hex } catch { out[k] = "\(error)" }
        }
        smcValues = out
    }

    // ana tick
    public func tick(_ ev: PowerEvent) async {
        if probing && ev == .tick { return }
        let temp = await readTemperature()
        guard let snap = BatteryReader.snapshot(temperatureOverride: temp) else { Log.error("pil okunamadı"); return }
        lastSnapshot = snap
        syncFromSystemSettings()
        let old = config.runtime
        let caps = capabilities
        let (d, rt) = ChargeEngine.decide(snapshot: snap, settings: config.settings, state: config.runtime, caps: caps, event: ev)
        config.runtime = rt
        transitionEvents(old: old, new: rt, decision: d)

        for b in backends {
            do { try await b.apply(d) } catch { Log.error("\(b.id.rawValue) uygulanamadı: \(error)") }
        }
        assertion.set(d.preventSleep, reason: "LMB: kalibrasyon / şarj tamamlanıyor")
        if d.reason != lastDecision?.reason { Log.info("karar: \(d.reason) [hedef \(d.target), native \(d.nativeLimit.map(String.init) ?? "-")]") }
        lastDecision = d

        if ev == .tick { await verify(snap, d, caps) }
        if snap.date.timeIntervalSince(lastHistory) >= 60 {
            history.record(snap); lastHistory = snap.date
            await refreshSMCValues()
        }
        if snap.date.timeIntervalSince(lastPrune) >= 86400 { history.prune(); lastPrune = snap.date }
        runSchedules(now: snap.date)
        calibrationReminder(now: snap.date)
        if config.runtime != old || ev != .tick { store.save(config) }
    }

    public func refreshLED() async {
        guard let d = lastDecision, d.led != .system else { return }
        try? await led.apply(d)
    }

    func syncFromSystemSettings() {
        if !dryRun, native.capabilities.contains(.limitNative80to100), PowerUIClient.shared.state() == 3,
           !native.weTempDisabled.value, Date().timeIntervalSince(native.lastChangeAt.value) > 90,
           config.runtime.topUpUntil == nil, config.runtime.calibration == nil {
            native.weTempDisabled.value = true
            config.runtime.topUpUntil = Date().addingTimeInterval(12 * 3600)
            event(.info, "Sistem Ayarları'ndan \"Şimdi Tam Şarj Et\" seçildi → LMB Top Up başlattı")
            return
        }
        guard !dryRun, native.capabilities.contains(.limitNative80to100), let applied = native.lastApplied.value,
              PowerUIClient.shared.state() == 1, Date().timeIntervalSince(native.lastChangeAt.value) > 90,
              config.settings.limitEnabled, config.runtime.topUpUntil == nil, config.runtime.calibration == nil,
              !config.runtime.heatPaused, let cur = native.currentLimit(), cur != applied else { return }
        native.lastApplied.value = cur
        config.settings.chargeLimit = cur
        event(.info, "Sistem Ayarları'ndan Şarj Limiti değişti → LMB limiti %\(cur)")
    }

    func transitionEvents(old: RuntimeState, new: RuntimeState, decision d: Decision) {
        if old.topUpUntil != nil && new.topUpUntil == nil { event(.topUpDone, "Top Up bitti, limit %\(config.settings.chargeLimit)'e döndü") }
        if old.dischargeActive && !new.dischargeActive { event(.dischargeDone, "Deşarj tamamlandı, adaptör açıldı") }
        if old.calibration != nil && new.calibration == nil && new.lastCalibrationDate != old.lastCalibrationDate {
            event(.calibrationDone, "Kalibrasyon tamamlandı")
        }
        if !old.heatPaused && new.heatPaused { event(.heat, "Isı koruması devrede: şarj duraklatıldı") }
        let w = Set(d.warnings)
        if w.contains(.unplugForCalibration) && !lastWarnings.contains(.unplugForCalibration) {
            event(.unplugForCalibration, "Kalibrasyon: %15'e boşaltmak için şarj kablosunu çıkar")
        }
        if w.contains(.heatNoStopMethod) && !lastWarnings.contains(.heatNoStopMethod) {
            event(.heat, "Pil sıcak ama bu sistemde şarjı durduracak yöntem yok (Hassas mod kapalı)")
        }
        lastWarnings = w
    }

    func verify(_ snap: BatterySnapshot, _ d: Decision, _ caps: Set<Capability>) async {
        let nativeOnly = caps.contains(.limitNative80to100) && !caps.contains(.pauseCharging)
            && !(config.settings.preciseMode && caps.contains(.disableAdapter))
        var (r, vs) = Verifier.evaluate(snapshot: snap, verifyTarget: d.verifyTarget, nativeOnly: nativeOnly, state: config.runtime.verifier)
        if forceVerifyFail {
            forceVerifyFail = false
            r = Verifier.Result(status: .limitNotEnforced, notify: true, reprobe: true)
            vs.alarmed = true; vs.reprobed = true
        }
        config.runtime.verifier = vs
        if r.status == .appleCalibrationSuspected && verifierStatus != .appleCalibrationSuspected {
            event(.appleCalibration, "Pil limitin üstüne şarj oluyor; Apple'ın kendi kalibrasyonu olabilir (son 7 günde ilk kez)")
        }
        verifierStatus = r.status
        if r.notify {
            event(.verifierAlarm, "LMB limiti uygulayamıyor. macOS güncellemesi pil kontrollerini değiştirmiş olabilir. Tanılama'ya bak.")
        }
        if r.reprobe { _ = await probe() }
    }

    func runSchedules(now: Date) {
        let (rules, results) = Scheduler.check(config.settings.schedules, now: now)
        guard !results.isEmpty else { return }
        config.settings.schedules = rules
        for (rule, outcome) in results {
            let name = rule.action == .topUp ? "Top Up" : "Kalibrasyon"
            switch outcome {
            case .run:
                if rule.action == .topUp { config.runtime.topUpUntil = now.addingTimeInterval(12 * 3600) }
                else if config.runtime.calibration == nil { config.runtime.calibration = CalibrationState(startedAt: now) }
                event(.scheduleRan, "Zamanlanmış \(name) başladı")
            case .missed:
                event(.scheduleMissed, rule.action == .calibration
                      ? "Zamanlanmış kalibrasyon kaçırıldı (Mac uykudaydı). Şimdi başlatılsın mı?"
                      : "Zamanlanmış \(name) kaçırıldı (Mac uykudaydı)")
            case .none: break
            }
        }
    }

    func calibrationReminder(now: Date) {
        let s = config.settings
        guard s.calibrationReminder, config.runtime.calibration == nil else { return }
        let period = TimeInterval(s.calibrationReminderDays) * 86400
        let last = config.runtime.lastCalibrationDate ?? startedAt
        let lastRem = config.runtime.lastCalibrationReminder ?? .distantPast
        guard now.timeIntervalSince(last) >= period, now.timeIntervalSince(lastRem) >= period else { return }
        config.runtime.lastCalibrationReminder = now
        event(.calibrationReminder, "Son kalibrasyonun üzerinden \(s.calibrationReminderDays) gün geçti. Kalibrasyon önerilir.")
    }

    // durum
    func status() -> DaemonStatus {
        var st = DaemonStatus(
            version: LMB.version, osVersion: osVersion, osBuild: osBuild, dryRun: dryRun, snapshot: lastSnapshot,
            settings: config.settings, runtime: config.runtime, decision: lastDecision,
            backends: backends.map { b in
                BackendStatus(id: b.id, probe: probeResults[b.id] ?? .unavailable("test edilmedi"),
                              active: !b.capabilities.isEmpty, detail: detail(b.id))
            },
            capabilities: Array(capabilities).sorted { $0.rawValue < $1.rawValue }, verifier: verifierStatus,
            nativeLimitNow: native.currentLimit(), optimizedChargingOn: nil, smcValues: smcValues, startedAt: startedAt)
        st.events = events
        return st
    }

    func detail(_ id: BackendID) -> String {
        switch id {
        case .native: return "PowerUI MCL · şu an \(native.currentLimit().map { "%\($0)" } ?? "?")"
        case .legacySMC: return "CHTE / CH0B+CH0C · " + legacy.extraKeys.value.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: " ")
        case .adapterCutoff: return "CHIE (08 kes / 00 aç)"
        case .led: return "ACLC (00 sistem, 01 kapalı, 03 yeşil, 04 turuncu)"
        }
    }

    // IPC
    public func handle(_ req: IPCRequest) async -> IPCResponse {
        func ok(_ v: some Encodable) -> IPCResponse { IPCResponse(id: req.id, ok: true, data: try? JSONValue.from(v)) }
        func fail(_ m: String) -> IPCResponse { IPCResponse(id: req.id, ok: false, error: m) }
        let now = Date()
        switch req.cmd {
        case .status: return ok(status())
        case .version: return ok(["version": LMB.version])
        case .getSettings: return ok(config.settings)
        case .setSettings:
            guard let s = try? req.args?.to(Settings.self) else { return fail("geçersiz ayarlar") }
            config.settings = s.clamped()
            store.save(config)
            Log.info("ayarlar güncellendi: limit \(config.settings.chargeLimit)")
            await tick(.tick)
            return ok(config.settings)
        case .startTopUp:
            config.runtime.topUpUntil = now.addingTimeInterval(12 * 3600)
        case .cancelTopUp:
            config.runtime.topUpUntil = nil
        case .startDischarge:
            guard capabilities.contains(.disableAdapter) else { return fail("Deşarj için adaptör kesme (CHIE) gerekli, bu sistemde çalışmıyor") }
            config.runtime.dischargeActive = true
        case .stopDischarge:
            config.runtime.dischargeActive = false
        case .startCalibration:
            config.runtime.calibration = CalibrationState(startedAt: now)
        case .cancelCalibration:
            config.runtime.calibration = nil
        case .probe:
            let r = await probe()
            await tick(.tick)
            return ok(Dictionary(uniqueKeysWithValues: r.map { ($0.key.rawValue, $0.value) }))
        case .history:
            let range = req.args?["range"]?.string.flatMap(HistoryRange.init(rawValue:)) ?? .day
            return ok(history.query(range))
        case .logs:
            return ok(Log.tail(req.args?["lines"]?.int ?? 200))
        case .safeReset, .disableLimit:
            config.settings.limitEnabled = false
            config.runtime.topUpUntil = nil
            config.runtime.dischargeActive = false
            config.runtime.calibration = nil
            store.save(config)
            await SafeReset.run(backends: backends, assertion: assertion)
            lastDecision = nil
            event(.info, "Acil sıfırlama yapıldı; limit devre dışı")
            return ok(status())
        case .debugForceVerifyFail:
            forceVerifyFail = true
        }
        store.save(config)
        await tick(.tick)
        return ok(status())
    }
}
