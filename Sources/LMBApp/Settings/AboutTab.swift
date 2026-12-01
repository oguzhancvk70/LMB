import AppKit
import LMBCore
import SwiftUI

struct AboutTab: View {
    @Environment(AppModel.self) private var model
    @State private var confirmHelper = false
    @State private var confirmUninstall = false
    @State private var message: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("LMB", value: LMB.version)
                LabeledContent("macOS", value: model.status.map { "\($0.osVersion) (\($0.osBuild))" } ?? ProcessInfo.processInfo.operatingSystemVersionString)
                LabeledContent("Helper", value: model.status?.version ?? (HelperInstaller.isInstalled ? "kurulu, yanıt yok" : "kurulu değil"))
                if model.versionMismatch { Text("Helper sürümü uygulamayla uyuşmuyor; yeniden kur.").foregroundStyle(.orange) }
            }
            Section("Helper") {
                Button("Helper'ı yeniden kur") {
                    message = HelperInstaller.install(cliLink: false) ?? "Helper kuruldu."
                    Task { await model.refresh() }
                }
            }
            Section("Kaldır") {
                Button("Sadece helper'ı kaldır (ayarlar kalır)") { confirmHelper = true }
                Button("LMB'yi tamamen kaldır", role: .destructive) { confirmUninstall = true }
                Text("Tamamen kaldır: adaptör ve LED sistem varsayılanına, Apple Şarj Limiti LMB kurulmadan önceki değerine döner; helper, servis, ayarlar, geçmiş, loglar, giriş öğesi, tercih ve önbellek dosyaları ve uygulamanın kendisi silinir.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let message { Text(message).font(.caption) }
            Text("Love My Battery · Oğuzhan Çevik · Yalnızca kişisel kullanım").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .confirmationDialog("LMB tamamen kaldırılsın mı?", isPresented: $confirmUninstall) {
            Button("Her şeyi kaldır", role: .destructive) {
                if let e = HelperInstaller.uninstallEverything() { message = e; return }
                NSApp.terminate(nil)
            }
        } message: {
            Text("Apple ayarları LMB öncesine döner ve LMB'ye ait her şey silinir. Geri alınamaz.")
        }
        .confirmationDialog("Helper kaldırılsın mı?", isPresented: $confirmHelper) {
            Button("Helper'ı kaldır", role: .destructive) {
                message = HelperInstaller.uninstallHelperOnly() ?? "Helper kaldırıldı; limit devre dışı."
                Task { await model.refresh() }
            }
        }
    }
}
