import LMBCore
import SwiftUI

struct SettingsRoot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                GeneralTab().tabItem { Label("Genel", systemImage: "gearshape") }
                ChargingTab().tabItem { Label("Şarj", systemImage: "bolt.batteryblock") }
                ProtectionTab().tabItem { Label("Koruma", systemImage: "thermometer.medium") }
                CalibrationTab().tabItem { Label("Kalibrasyon", systemImage: "arrow.triangle.2.circlepath") }
                ScheduleTab().tabItem { Label("Zamanlama", systemImage: "calendar") }
                StatsTab().tabItem { Label("İstatistik", systemImage: "chart.xyaxis.line") }
                DiagnosticsTab().tabItem { Label("Tanılama", systemImage: "stethoscope") }
                AboutTab().tabItem { Label("Hakkında", systemImage: "info.circle") }
            }
            .frame(minHeight: 440)
            PersistentUpdateNotice()
                .padding([.horizontal, .bottom], 12)
                .padding(.top, 6)
        }
        .frame(width: 640)
        .onAppear { model.settingsOpen = true; Task { await model.refresh() } }
        .onDisappear { model.settingsOpen = false }
    }
}

struct PersistentUpdateNotice: View {
    static let text = """
    ⚠️ Hatırlatma: LMB, macOS'un belgelenmemiş pil kontrollerini kullanır. Büyük bir macOS \
    güncellemesinden sonra bir terslik hissedersen (limit tutmuyor, pil %100'e gidiyor, \
    LED yanlış renkte), büyük ihtimalle Apple bu kontrolleri değiştirmiştir ve LMB'nin \
    yamalanması gerekir. Ayarlar › Tanılama › "Yeniden Tara" ile kontrol et.
    """

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(Self.text.replacingOccurrences(of: "⚠️ ", with: ""))
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.yellow.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.orange.opacity(0.7), lineWidth: 1))
        .accessibilityLabel(Self.text)
    }
}

struct DaemonGate<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder var content: (DaemonStatus) -> Content

    var body: some View {
        if let s = model.status {
            content(s)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "bolt.horizontal.circle").font(.largeTitle).foregroundStyle(.secondary)
                Text("Daemon'a bağlanılamıyor").font(.headline)
                Text(model.connectionError ?? "").font(.caption).foregroundStyle(.secondary)
                Text("Hakkında sekmesinden helper'ı kurabilirsin.").font(.caption)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

extension Binding where Value: Sendable {
    @MainActor init(_ model: AppModel, _ kp: WritableKeyPath<LMBCore.Settings, Value>) {
        nonisolated(unsafe) let k = kp
        self.init(get: { MainActor.assumeIsolated { model.settings[keyPath: k] } },
                  set: { v in MainActor.assumeIsolated { model.update { $0[keyPath: k] = v } } })
    }
}
