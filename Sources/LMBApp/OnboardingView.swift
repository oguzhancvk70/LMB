import AppKit
import LMBCore
import SwiftUI

struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var step = 0
    @State private var optimizedOff = false
    @State private var cli = true
    @State private var installError: String?
    @State private var limit: Double = 80

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(["Hoş geldin", "Optimize Edilmiş Şarj", "Helper kurulumu", "Tarama sonucu", "Limit seçimi"][step])
                .font(.title2.bold())
            Group {
                switch step {
                case 0:
                    Text("LMB, pilini korumak için şarjı seçtiğin limitte tutar. Arka planda çalışan küçük bir yardımcı (helper) ile Apple'ın Şarj Limiti'ni ve desteklenen SMC kontrollerini yönetir.")
                case 1:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Apple'ın Optimize Edilmiş Pil Şarjı LMB ile çakışır. Sistem Ayarları › Pil › Şarj bölümünden kapat.")
                        Button("Pil Ayarlarını Aç") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!) }
                        Toggle("Kapattım / zaten kapalı", isOn: $optimizedOff)
                    }
                case 2:
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Helper root yetkisiyle çalışır. Kur'a basınca macOS şifreni soracak.")
                        Toggle("lmbctl komutunu /usr/local/bin'e bağla", isOn: $cli)
                        if model.connected { Label("Helper çalışıyor", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                        if let installError { Text(installError).foregroundStyle(.red).font(.caption) }
                        Button(HelperInstaller.isInstalled ? "Helper'ı yeniden kur" : "Helper'ı Kur") {
                            installError = HelperInstaller.install(cliLink: cli)
                            Task { try? await Task.sleep(for: .seconds(1)); await model.refresh() }
                        }
                    }
                case 3:
                    VStack(alignment: .leading, spacing: 6) {
                        if let s = model.status {
                            ForEach(s.backends) { b in
                                HStack { Text(Display.backendName(b.id)).bold(); Spacer(); Text(b.probe.label).font(.caption) }
                            }
                            Button(model.probeRunning ? "Taranıyor…" : "Yeniden Tara") { Task { await model.probe() } }
                                .disabled(model.probeRunning)
                        } else {
                            Text("Daemon'a bağlanılamıyor. Bir önceki adımda helper'ı kur.").foregroundStyle(.red)
                        }
                    }
                default:
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Slider(value: $limit, in: 20...100, step: 1); Text("%\(Int(limit))").monospacedDigit() }
                        Text("Önerilen: %80. Apple'ın limiti 80–100 arasında %5 adımla çalışır.").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
            HStack {
                if step > 0 { Button("Geri") { step -= 1 } }
                Spacer()
                if step < 4 {
                    Button("İleri") { step += 1 }
                        .keyboardShortcut(.defaultAction)
                        .disabled(step == 1 && !optimizedOff || step == 2 && !model.connected)
                } else {
                    Button("Bitir") {
                        model.update { $0.chargeLimit = Int(limit); $0.limitEnabled = true }
                        model.onboardingDone = true
                        dismissWindow(id: "onboarding")
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .frame(width: 460)
    }
}
