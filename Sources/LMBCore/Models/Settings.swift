import Foundation

public struct ScheduleRule: Codable, Sendable, Hashable, Identifiable {
    public enum Action: String, Codable, Sendable, CaseIterable { case topUp, calibration }
    public enum Repeat: Codable, Sendable, Hashable {
        case weekly(weekday: Int)
        case monthly(day: Int)
    }
    public var id: UUID
    public var action: Action
    public var repeatRule: Repeat
    public var hour: Int
    public var minute: Int
    public var enabled: Bool
    public var lastRun: Date?
    public var missed: Bool

    public init(id: UUID = UUID(), action: Action, repeatRule: Repeat, hour: Int, minute: Int, enabled: Bool = true) {
        self.id = id; self.action = action; self.repeatRule = repeatRule
        self.hour = hour; self.minute = minute; self.enabled = enabled
        self.lastRun = nil; self.missed = false
    }
}

public struct Settings: Codable, Sendable, Equatable {
    public var chargeLimit = 80
    public var sailingGap = 5
    public var preciseMode = false
    public var heatProtection = true
    public var heatThreshold = 35
    public var stopChargingInSleep = true
    public var preventSleepBelowLimit = false
    public var ledMode: LEDMode = .auto
    public var experimentalNativeBelow80 = false
    public var calibrationReminder = true
    public var calibrationReminderDays = 30
    public var schedules: [ScheduleRule] = []
    public var limitEnabled = true

    public init() {}

    public func clamped() -> Settings {
        var s = self
        s.chargeLimit = min(max(s.chargeLimit, 20), 100)
        s.sailingGap = min(max(s.sailingGap, 1), 10)
        s.heatThreshold = min(max(s.heatThreshold, 30), 45)
        s.calibrationReminderDays = min(max(s.calibrationReminderDays, 7), 90)
        return s
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        chargeLimit = try c.decodeIfPresent(Int.self, forKey: .chargeLimit) ?? d.chargeLimit
        sailingGap = try c.decodeIfPresent(Int.self, forKey: .sailingGap) ?? d.sailingGap
        preciseMode = try c.decodeIfPresent(Bool.self, forKey: .preciseMode) ?? d.preciseMode
        heatProtection = try c.decodeIfPresent(Bool.self, forKey: .heatProtection) ?? d.heatProtection
        heatThreshold = try c.decodeIfPresent(Int.self, forKey: .heatThreshold) ?? d.heatThreshold
        stopChargingInSleep = try c.decodeIfPresent(Bool.self, forKey: .stopChargingInSleep) ?? d.stopChargingInSleep
        preventSleepBelowLimit = try c.decodeIfPresent(Bool.self, forKey: .preventSleepBelowLimit) ?? d.preventSleepBelowLimit
        ledMode = try c.decodeIfPresent(LEDMode.self, forKey: .ledMode) ?? d.ledMode
        experimentalNativeBelow80 = try c.decodeIfPresent(Bool.self, forKey: .experimentalNativeBelow80) ?? d.experimentalNativeBelow80
        calibrationReminder = try c.decodeIfPresent(Bool.self, forKey: .calibrationReminder) ?? d.calibrationReminder
        calibrationReminderDays = try c.decodeIfPresent(Int.self, forKey: .calibrationReminderDays) ?? d.calibrationReminderDays
        schedules = try c.decodeIfPresent([ScheduleRule].self, forKey: .schedules) ?? d.schedules
        limitEnabled = try c.decodeIfPresent(Bool.self, forKey: .limitEnabled) ?? d.limitEnabled
    }
}
