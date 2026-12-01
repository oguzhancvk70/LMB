import AppKit
import LMBCore
import SwiftUI

struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @State private var limit: Double = 80
    @State private var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let s = model.status {
                header(s)
                if model.versionMismatch { banner("Helper sürümü (\(s.version)) uygulamayla uyuşmuyor. Ayarlar › Hakkında › Helper'ı yeniden kur.", .orange) }
                if s.verifier == .limitNotEnforced { banner("LMB limiti uygulayamıyor. macOS güncellemesi pil kontrollerini değiştirmiş olabilir. Tanılama'ya bak.", .red) }
                if s.verifier == .appleCalibrationSuspected { banner("Limitin üstüne şarj: Apple'ın kendi kalibrasyonu olabilir.", .yellow) }
                ForEach(s.decision?.warnings ?? [], id: \.self) { w in
                    if w != .adapterToggleThrottled { banner(Display.warningText(w), .yellow) }
                }
                limitSlider(s)
                quickButtons(s)
                PowerFlowView(snapshot: s.snapshot)
            } else {
                disconnected
            }
            if let e = model.lastError { Text(e).font(.caption).foregroundStyle(.red) }
            Divider()
            HStack {
                Button("Ayarlar…") { openSettings(); NSApp.activate(ignoringOtherApps: true) }
                    .keyboardShortcut(",")
                Spacer()
                Button("Çıkış") { quit() }.keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 320)
        .onAppear { model.windowOpen = true; Task { await model.refresh() } }
        .onDisappear { model.windowOpen = false }
        .onChange(of: model.status?.settings.chargeLimit) { _, v in if !editing, let v { limit = Double(v) } }
        .task { limit = Double(model.settings.chargeLimit) }
    }

    func header(_ s: DaemonStatus) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("\(s.snapshot?.percent ?? 0)%").font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Circle().fill(Display.modeColor(s)).frame(width: 8, height: 8)
                    Text(s.decision?.reason ?? "—").font(.callout)
                }
                Text(s.backends.filter(\.active).map { Display.backendName($0.id) }.joined(separator: " · ").ifEmpty("Backend yok"))
                    .font(.caption).foregroundStyle(.secondary)
                if s.dryRun { Text("DRY-RUN").font(.caption2.bold()).foregroundStyle(.orange) }
            }
        }
    }

    func limitSlider(_ s: DaemonStatus) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Şarj limiti").font(.subheadline)
                Spacer()
                Text("%\(Int(limit))").monospacedDigit().bold()
            }
            Slider(value: $limit, in: 20...100, step: 1) { e in
                editing = e
                if !e { model.update { $0.chargeLimit = Int(limit); $0.limitEnabled = true } }
            }
            if !s.settings.limitEnabled {
                Button("Limit devre dışı — yeniden etkinleştir") { model.update { $0.limitEnabled = true } }.font(.caption)
            }
            let native = s.capabilities.contains(.limitNative80to100)
            let exact = s.capabilities.contains(.pauseCharging) || (s.settings.preciseMode && s.capabilities.contains(.disableAdapter))
            if native && !exact && (Int(limit) < 80 || Int(limit) % 5 != 0) {
                Text("Bu değer Hassas mod gerektirir. Apple limiti %\(ChargeEngine.nativeValue(for: Int(limit), settings: s.settings, caps: Set(s.capabilities))) olarak uygulanır.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    func quickButtons(_ s: DaemonStatus) -> some View {
        let rt = s.runtime
        let canDischarge = s.capabilities.contains(.disableAdapter)
        return HStack {
            if rt.topUpUntil != nil {
                Button("Top Up iptal") { Task { await model.send(.cancelTopUp) } }
            } else {
                Button("%100'e doldur") { Task { await model.send(.startTopUp) } }
            }
            if rt.dischargeActive {
                Button("Deşarjı durdur") { Task { await model.send(.stopDischarge) } }
            } else {
                Button("Limite boşalt") { Task { await model.send(.startDischarge) } }
                    .disabled(!canDischarge || (s.snapshot?.percent ?? 0) <= s.settings.chargeLimit)
                    .help(canDischarge ? "" : "Adaptör kesme (CHIE) bu sistemde çalışmıyor")
            }
            if rt.calibration != nil {
                Button("Kalibrasyon iptal") { Task { await model.send(.cancelCalibration) } }
            } else {
                Button("Kalibrasyon") { Task { await model.send(.startCalibration) } }
            }
        }
        .controlSize(.small)
        .disabled(model.busy)
    }

    var disconnected: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Daemon'a bağlanılamıyor", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            Text(model.connectionError ?? "").font(.caption).foregroundStyle(.secondary)
            Button(HelperInstaller.isInstalled ? "Helper'ı yeniden kur" : "Helper'ı kur") {
                if let e = HelperInstaller.install(cliLink: false) { model.lastError = e }
                Task { await model.refresh() }
            }
            Button("Kurulum sihirbazı") { openWindow(id: "onboarding"); NSApp.activate(ignoringOtherApps: true) }
        }
    }

    func banner(_ t: String, _ c: Color) -> some View {
        Text(t).font(.caption).padding(6).frame(maxWidth: .infinity, alignment: .leading)
            .background(c.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(c.opacity(0.5)))
    }

    func quit() {
        let a = NSAlert()
        a.messageText = "LMB'den çıkılsın mı?"
        a.informativeText = "Daemon arka planda limiti uygulamaya devam eder."
        a.addButton(withTitle: "Sadece uygulamayı kapat")
        a.addButton(withTitle: "Limiti de devre dışı bırak")
        a.addButton(withTitle: "Vazgeç")
        NSApp.activate(ignoringOtherApps: true)
        switch a.runModal() {
        case .alertFirstButtonReturn: NSApp.terminate(nil)
        case .alertSecondButtonReturn:
            Task { await model.send(.disableLimit); NSApp.terminate(nil) }
        default: break
        }
    }
}

struct PowerFlowView: View {
    let snapshot: BatterySnapshot?

    var body: some View {
        if let s = snapshot {
            let batt = s.batteryPowerW ?? 0
            HStack(spacing: 6) {
                flow("powerplug.fill", s.externalConnected ? "\(s.adapterWatts ?? 0) W" : "—")
                Image(systemName: "arrow.right").foregroundStyle(s.externalConnected ? .primary : .tertiary)
                flow("laptopcomputer", s.systemPowerW.map { String(format: "%.1f W", $0) } ?? "—")
                Image(systemName: batt >= 0 ? "arrow.right" : "arrow.left").foregroundStyle(abs(batt) < 0.1 ? .tertiary : .primary)
                flow("battery.75percent", String(format: "%+.1f W", batt))
            }
            .font(.caption)
            .frame(maxWidth: .infinity)
        }
    }

    func flow(_ icon: String, _ text: String) -> some View {
        VStack(spacing: 2) { Image(systemName: icon); Text(text).monospacedDigit() }.frame(minWidth: 60)
    }
}

extension String {
    func ifEmpty(_ s: String) -> String { isEmpty ? s : self }
}
