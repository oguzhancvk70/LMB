import AppKit
import LMBCore
import SwiftUI

@main
struct LMBApp: App {
    @State private var model = AppModel.shared

    init() {
        if CommandLine.arguments.contains("--render-tabs") { RenderCheck.runIfRequested() }
        else { Notifier.requestAuthorization(); AppModel.shared.start() }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environment(model)
        } label: {
            StatusIcon(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsRoot()
                .environment(model)
        }

        Window("LMB'ye Hoş Geldin", id: "onboarding") {
            OnboardingView()
                .environment(model)
        }
        .windowResizability(.contentSize)
    }
}

enum Display {
    static func modeColor(_ s: DaemonStatus?) -> Color {
        guard let s else { return .red }
        if s.verifier == .limitNotEnforced { return .red }
        switch s.decision?.mode {
        case .holding, .sailing: return .green
        case .charging, .topUp, .calibrating: return .orange
        case .discharging: return .blue
        case .heatPaused: return .yellow
        case .monitoring: return .gray
        default: return .secondary
        }
    }

    static func warningText(_ w: EngineWarning) -> String {
        switch w {
        case .heatNoStopMethod: return "Pil sıcak; şarjı durduracak yöntem yok (Hassas mod kapalı). Sadece uyarı veriliyor."
        case .unplugForCalibration: return "Kalibrasyon: %15'e inmek için şarj kablosunu çıkar."
        case .nativeRoundedUp: return "Bu değer Hassas mod gerektirir; Apple limiti bir üst geçerli değere yuvarlandı."
        case .noBackend: return "Çalışan şarj kontrol yöntemi yok: izleme modu."
        case .dischargeNeedsAdapter: return "Deşarj için adaptör kesme (CHIE) gerekli."
        case .adapterToggleThrottled: return "Adaptör en az 60 sn arayla açılıp kapanır; bekleniyor."
        }
    }

    static func backendName(_ id: BackendID) -> String {
        switch id {
        case .native: return "Apple Şarj Limiti (native)"
        case .legacySMC: return "Klasik SMC (CHTE/CH0B)"
        case .adapterCutoff: return "Adaptör kesme (CHIE)"
        case .led: return "MagSafe LED (ACLC)"
        }
    }
}
