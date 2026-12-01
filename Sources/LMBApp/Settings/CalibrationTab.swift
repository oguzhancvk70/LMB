import LMBCore
import SwiftUI

struct CalibrationTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DaemonGate { s in
            Form {
                Section("Kalibrasyon") {
                    if let c = s.runtime.calibration {
                        Text(c.step.title).font(.headline)
                        ProgressView(value: c.progress)
                        Text("Başlangıç: \(c.startedAt.formatted(date: .abbreviated, time: .shortened))").font(.caption)
                        Button("İptal", role: .destructive) { Task { await model.send(.cancelCalibration) } }
                    } else {
                        Text("Adımlar: %100'e şarj → 1 saat bekle → %15'e boşalt → %100'e şarj → 1 saat bekle → normal limite dön.")
                            .font(.caption).foregroundStyle(.secondary)
                        if !s.capabilities.contains(.disableAdapter) {
                            Text("Adaptör kesme yok: 3. adımda şarj kablosunu çıkarman istenecek.").font(.caption).foregroundStyle(.orange)
                        }
                        Button("Kalibrasyonu başlat") { Task { await model.send(.startCalibration) } }
                    }
                    LabeledContent("Son kalibrasyon", value: s.runtime.lastCalibrationDate?.formatted(date: .abbreviated, time: .omitted) ?? "Hiç")
                }
                Section("Hatırlatıcı") {
                    Toggle("Kalibrasyon hatırlat", isOn: Binding(model, \.calibrationReminder))
                    Stepper("Her \(s.settings.calibrationReminderDays) günde bir", value: Binding(model, \.calibrationReminderDays), in: 7...90)
                }
            }
            .formStyle(.grouped)
        }
    }
}
