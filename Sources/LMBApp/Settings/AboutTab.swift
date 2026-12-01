import AppKit
import LMBCore
import SwiftUI

struct AboutTab: View {
    @Environment(AppModel.self) private var model
    @State private var purge = false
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
                Toggle("Ayarları, geçmişi ve logları da sil", isOn: $purge)
                Button("LMB'yi tamamen kaldır", role: .destructive) { confirmUninstall = true }
            }
            if let message { Text(message).font(.caption) }
            Text("Love My Battery · Oğuzhan Çevik · Yalnızca kişisel kullanım").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .confirmationDialog("LMB tamamen kaldırılsın mı?", isPresented: $confirmUninstall) {
            Button("Kaldır", role: .destructive) {
                if let e = HelperInstaller.uninstallAll(purge: purge) { message = e; return }
                NSWorkspace.shared.recycle([URL(fileURLWithPath: Bundle.main.bundlePath)]) { _, _ in
                    DispatchQueue.main.async { NSApp.terminate(nil) }
                }
            }
        } message: {
            Text("Önce güvenli varsayılana dönülür, sonra helper ve uygulama silinir.")
        }
    }
}
