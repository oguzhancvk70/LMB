import LMBCore
import SwiftUI

struct ScheduleTab: View {
    @Environment(AppModel.self) private var model
    @State private var action: ScheduleRule.Action = .topUp
    @State private var monthly = false
    @State private var weekday = 6
    @State private var day = 1
    @State private var time = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: Date())!

    var body: some View {
        DaemonGate { s in
            Form {
                Section("Kurallar") {
                    if s.settings.schedules.isEmpty { Text("Kural yok").foregroundStyle(.secondary) }
                    ForEach(s.settings.schedules) { r in
                        HStack {
                            Toggle(isOn: Binding(get: { r.enabled }, set: { v in
                                model.update { st in if let i = st.schedules.firstIndex(where: { $0.id == r.id }) { st.schedules[i].enabled = v } }
                            })) { Text(describe(r)) }
                            if r.missed { Text("kaçırıldı").font(.caption).foregroundStyle(.orange) }
                            Button(role: .destructive) { model.update { $0.schedules.removeAll { $0.id == r.id } } } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless)
                        }
                    }
                }
                Section("Yeni kural") {
                    Picker("İşlem", selection: $action) {
                        Text("Top Up (%100)").tag(ScheduleRule.Action.topUp)
                        Text("Kalibrasyon").tag(ScheduleRule.Action.calibration)
                    }
                    Picker("Tekrar", selection: $monthly) { Text("Haftalık").tag(false); Text("Aylık").tag(true) }.pickerStyle(.segmented)
                    if monthly {
                        Stepper("Ayın \(day). günü", value: $day, in: 1...28)
                    } else {
                        Picker("Gün", selection: $weekday) {
                            ForEach(1...7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0 - 1]).tag($0) }
                        }
                    }
                    DatePicker("Saat", selection: $time, displayedComponents: .hourAndMinute)
                    Button("Ekle") {
                        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                        let rule = ScheduleRule(action: action, repeatRule: monthly ? .monthly(day: day) : .weekly(weekday: weekday),
                                                hour: c.hour ?? 7, minute: c.minute ?? 0)
                        model.update { $0.schedules.append(rule) }
                    }
                    Text("Mac uykudaysa kaçan görev otomatik çalıştırılmaz, \"kaçırıldı\" olarak işaretlenir.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
        }
    }

    func describe(_ r: ScheduleRule) -> String {
        let what = r.action == .topUp ? "Top Up" : "Kalibrasyon"
        let t = String(format: "%02d:%02d", r.hour, r.minute)
        switch r.repeatRule {
        case .weekly(let wd): return "Her \(Calendar.current.weekdaySymbols[wd - 1]) \(t) · \(what)"
        case .monthly(let d): return "Her ayın \(d)'i \(t) · \(what)"
        }
    }
}
