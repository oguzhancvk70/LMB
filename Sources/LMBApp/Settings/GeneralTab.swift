import LMBCore
import SwiftUI

struct GeneralTab: View {
    @Environment(AppModel.self) private var model
    @State private var login = LoginItem.enabled

    var body: some View {
        @Bindable var m = model
        Form {
            Toggle("Girişte başlat", isOn: $login)
                .onChange(of: login) { _, v in LoginItem.set(v); login = LoginItem.enabled }
            Toggle("Menü ikonunda yüzdeyi göster", isOn: $m.showPercent)
            Toggle("Bildirimler", isOn: $m.notificationsOn)
            Section("Optimize Edilmiş Pil Şarjı") {
                Text("Apple'ın Optimize Edilmiş Pil Şarjı LMB ile çakışır. Sistem Ayarları › Pil › Şarj bölümünden kapalı olduğundan emin ol.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Pil Ayarlarını Aç") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension")!) }
            }
        }
        .formStyle(.grouped)
    }
}
