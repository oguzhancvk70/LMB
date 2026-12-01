import Charts
import LMBCore
import SwiftUI

struct StatsTab: View {
    @Environment(AppModel.self) private var model
    @State private var range: HistoryRange = .day

    var body: some View {
        DaemonGate { s in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("", selection: $range) {
                        Text("24 saat").tag(HistoryRange.day)
                        Text("7 gün").tag(HistoryRange.week)
                        Text("30 gün").tag(HistoryRange.month)
                    }
                    .pickerStyle(.segmented)
                    details(s.snapshot)
                    chart("Yüzde", unit: "%", \.percentD, .green, 0...100)
                    chart("Sıcaklık", unit: "°C", \.tempD, .orange, nil)
                    chart("Sağlık (yaklaşık)", unit: "%", \.healthD, .blue, nil)
                }
                .padding()
            }
            .task(id: range) { await model.loadHistory(range) }
        }
    }

    func details(_ b: BatterySnapshot?) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
            GridRow { Text("Yüzde (macOS)"); Text(b.map { "%\($0.percent)" } ?? "—") }
            GridRow { Text("Donanım yüzdesi"); Text(b?.hardwarePercent.map { String(format: "%%%.1f", $0) } ?? "—") }
            GridRow { Text("Sağlık"); Text(b?.healthPercent.map { String(format: "≈ %%%.1f", $0) } ?? "—") }
            GridRow { Text("Döngü"); Text(b?.cycleCount.map(String.init) ?? "—") }
            GridRow { Text("Voltaj / akım"); Text("\(b?.voltageMV.map { String(format: "%.2f V", Double($0) / 1000) } ?? "—") · \(b?.amperageMA.map { "\($0) mA" } ?? "—")") }
        }
        .font(.caption)
    }

    func chart(_ title: String, unit: String, _ kp: KeyPath<HistoryPoint, Double?>, _ color: Color, _ domain: ClosedRange<Double>?) -> some View {
        let pts = model.history.compactMap { p in p[keyPath: kp].map { (p.date, $0) } }
        return VStack(alignment: .leading) {
            Text(title).font(.headline)
            if pts.isEmpty {
                Text("Henüz veri yok").font(.caption).foregroundStyle(.secondary).frame(height: 120)
            } else {
                Chart(pts, id: \.0) { p in
                    LineMark(x: .value("Zaman", p.0), y: .value(unit, p.1)).foregroundStyle(color)
                }
                .chartYScale(domain: domain ?? autoDomain(pts.map(\.1)))
                .frame(height: 120)
            }
        }
    }

    func autoDomain(_ v: [Double]) -> ClosedRange<Double> {
        let lo = (v.min() ?? 0) - 1, hi = (v.max() ?? 1) + 1
        return lo...max(hi, lo + 1)
    }
}

extension HistoryPoint {
    var percentD: Double? { Double(percent) }
    var tempD: Double? { temperatureC }
    var healthD: Double? { healthPercent }
}
