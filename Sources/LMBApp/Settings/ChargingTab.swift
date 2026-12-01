import LMBCore
import SwiftUI

struct ChargingTab: View {
    @Environment(AppModel.self) private var model
    @State private var limit: Double = 80

    var body: some View {
        DaemonGate { s in
            let caps = Set(s.capabilities)
            let native = caps.contains(.limitNative80to100)
            let legacy = caps.contains(.pauseCharging)
            Form {
                Section("Şarj limiti") {
                    Toggle("Limit etkin", isOn: Binding(model, \.limitEnabled))
                    HStack {
                        Slider(value: $limit, in: 20...100, step: 1) { e in
                            if !e { model.update { $0.chargeLimit = Int(limit) } }
                        }
                        Text("%\(Int(limit))").monospacedDigit().frame(width: 44)
                    }
                    if native && !legacy {
                        let nv = ChargeEngine.nativeValue(for: Int(limit), settings: s.settings, caps: caps)
                        if nv != Int(limit) {
                            Text(s.settings.preciseMode && caps.contains(.disableAdapter)
                                 ? "Bu değer Hassas mod ile (adaptör kesme) uygulanır; Apple limiti %\(nv)."
                                 : "Bu değer Hassas mod gerektirir. Hassas mod kapalı olduğu için Apple limiti %\(nv) olarak uygulanır.")
                                .font(.caption).foregroundStyle(.orange)
                        }
                        Text("Bu değer Sistem Ayarları'ndaki Şarj Limiti ile senkron.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Sailing") {
                    if legacy || (s.settings.preciseMode && caps.contains(.disableAdapter)) {
                        Stepper("Sailing aralığı: %\(s.settings.sailingGap)", value: Binding(model, \.sailingGap), in: 1...10)
                        Text("Limite ulaştıktan sonra pil %\(s.settings.chargeLimit - s.settings.sailingGap) altına inene kadar şarj başlamaz.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        LabeledContent("Sailing", value: "Apple tarafından yönetiliyor (≈%5)")
                    }
                }
                Section("Hassas mod (adaptör kesme)") {
                    Toggle("Hassas modu aç", isOn: Binding(model, \.preciseMode))
                        .disabled(!caps.contains(.disableAdapter))
                    Text("Mac limitte pilden çalışır; günde yaklaşık 1 ek şarj döngüsü ekleyebilir.")
                        .font(.caption).foregroundStyle(.orange)
                    if !caps.contains(.disableAdapter) {
                        Text("Adaptör kesme (CHIE) bu sistemde çalışmıyor.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("MagSafe LED") {
                    Picker("LED", selection: Binding(model, \.ledMode)) {
                        Text("Otomatik (sistem)").tag(LEDMode.auto)
                        Text("Limitte yeşil").tag(LEDMode.greenAtLimit)
                        Text("Kapalı").tag(LEDMode.off)
                    }
                    .disabled(!caps.contains(.led))
                    if !caps.contains(.led) {
                        Text("Bu macOS sürümünde desteklenmiyor.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Section("Deneysel") {
                    Toggle("Deneysel: 80 altı native limit", isOn: Binding(model, \.experimentalNativeBelow80))
                        .disabled(!caps.contains(.nativeBelow80))
                    Text("Doğrulanmamış bir Apple kod yoluna dayanır; bu sistemde etkin değil.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .onAppear { limit = Double(s.settings.chargeLimit) }
        }
    }
}
