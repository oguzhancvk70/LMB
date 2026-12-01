import Foundation
import LMBCore
import UserNotifications

enum Notifier {
    static func requestAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func post(_ e: DaemonEvent) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let c = UNMutableNotificationContent()
        c.title = title(e.kind)
        c.body = e.message
        if e.kind == .verifierAlarm { c.sound = .default }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lmb.\(e.id)", content: c, trigger: nil))
    }

    static func title(_ k: DaemonEvent.Kind) -> String {
        switch k {
        case .verifierAlarm: return "LMB: limit uygulanamıyor"
        case .appleCalibration: return "LMB: Apple kalibrasyonu olabilir"
        case .osChanged: return "LMB: macOS değişti"
        case .probeResult: return "LMB: backend taraması"
        case .scheduleRan, .scheduleMissed: return "LMB: zamanlama"
        case .calibrationReminder, .calibrationDone, .unplugForCalibration: return "LMB: kalibrasyon"
        case .topUpDone: return "LMB: Top Up"
        case .dischargeDone: return "LMB: deşarj"
        case .heat: return "LMB: ısı koruması"
        case .info: return "LMB"
        }
    }
}
