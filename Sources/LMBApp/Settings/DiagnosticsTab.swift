import AppKit
import LMBCore
import SwiftUI
import UniformTypeIdentifiers

struct DiagnosticsTab: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        DaemonGate { s in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    GroupBox("Backend durumu · macOS \(s.osVersion) (\(s.osBuild))") {
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                            ForEach(s.backends) { b in
                                GridRow {
                                    Text(Display.backendName(b.id)).bold()
                                    Text(b.probe.label)
                                    Text(b.active ? "aktif" : "—").foregroundStyle(b.active ? .green : .secondary)
                                }
                                GridRow { Text(""); Text(b.detail).font(.caption2).foregroundStyle(.secondary).gridCellColumns(2) }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        HStack {
                            Button(model.probeRunning ? "Taranıyor…" : "Yeniden Tara") { Task { await model.probe() } }
                                .disabled(model.probeRunning)
                            if let d = s.runtime.lastProbeDate { Text("Son tarama: \(d.formatted())").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    GroupBox("Canlı değerler") {
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 3) {
                            GridRow { Text("Mod"); Text(s.decision?.mode.rawValue ?? "—") }
                            GridRow { Text("Hedef / native"); Text("%\(s.decision?.target ?? 0) / \(s.nativeLimitNow.map { "%\($0)" } ?? "—")") }
                            GridRow { Text("Doğrulayıcı"); Text(s.verifier.rawValue) }
                            GridRow { Text("Şarj oluyor"); Text(s.snapshot?.isCharging == true ? "evet" : "hayır") }
                            ForEach(s.smcValues.sorted(by: { $0.key < $1.key }), id: \.key) { k, v in
                                GridRow { Text(k).monospaced(); Text(v).monospaced() }
                            }
                        }
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    GroupBox("Log (son 200 satır, en yeni üstte)") {
                        ScrollView {
                            Text(model.logs.reversed().joined(separator: "\n")).font(.system(size: 10, design: .monospaced))
                                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(height: 160)
                        HStack {
                            Button("Yenile") { Task { await model.loadLogs() } }
                            Button("Tanılama raporunu dışa aktar…") { export() }
                        }
                    }
                    GroupBox("Acil durum") {
                        Text("Her şeyi güvenli varsayılana döndürür: adaptör açık, şarj serbest, LED otomatik, Apple limiti LMB'den önceki değerine. Limit devre dışı kalır.")
                            .font(.caption)
                        Button("Acil Sıfırla", role: .destructive) { confirmReset = true }
                    }
                }
                .padding()
            }
            .task { await model.loadLogs() }
            .confirmationDialog("Her şey güvenli varsayılana döndürülsün mü?", isPresented: $confirmReset) {
                Button("Acil Sıfırla", role: .destructive) { Task { await model.send(.safeReset) } }
            }
        }
    }

    func export() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "LMB-tanilama-\(Date().formatted(.iso8601.year().month().day())).txt"
        p.allowedContentTypes = [.plainText]
        if p.runModal() == .OK, let url = p.url {
            try? model.diagnosticsReport().write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
