import LMBCore
import SwiftUI

struct ProtectionTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DaemonGate { s in
            let caps = Set(s.capabilities)
            Form {
                Section("Isı koruması") {
                    Toggle("Isı korumasını aç", isOn: Binding(model, \.heatProtection))
                    Stepper("Eşik: \(s.settings.heatThreshold) °C", value: Binding(model, \.heatThreshold), in: 30...45)
                    Text("Pil sıcaklığı eşiği aşınca şarj durur, \(s.settings.heatThreshold - 2) °C altına inince devam eder.")
                        .font(.caption).foregroundStyle(.secondary)
                    LabeledContent("Şu anki sıcaklık", value: s.snapshot?.temperatureC.map { String(format: "%.1f °C", $0) } ?? "—")
                    LabeledContent("Durdurma yolu", value: heatPath(caps, s.settings))
                }
                Section("Uyku") {
                    Toggle("Uykudayken şarjı durdur", isOn: Binding(model, \.stopChargingInSleep))
                    Text(caps.contains(.limitNative80to100) ? "Apple limiti uykuda da geçerli." : "Klasik SMC'de uyku öncesi şarj engeli yazılır.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Limitin altındayken uykuyu engelle", isOn: Binding(model, \.preventSleepBelowLimit))
                        .disabled(!caps.contains(.pauseCharging))
                    Text("Adaptör kesme aktifken uyku öncesi adaptör her zaman açılır.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }

    func heatPath(_ caps: Set<Capability>, _ s: LMBCore.Settings) -> String {
        if caps.contains(.pauseCharging) { return "Klasik SMC (şarjı durdur)" }
        if s.preciseMode && caps.contains(.disableAdapter) { return "Native limit + adaptör kesme" }
        if caps.contains(.limitNative80to100) { return "Native limit (yetersizse sadece uyarı)" }
        return "Sadece uyarı"
    }
}
