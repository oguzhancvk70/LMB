import Foundation

public struct DaemonEvent: Codable, Sendable, Identifiable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case verifierAlarm, appleCalibration, osChanged, probeResult, scheduleRan, scheduleMissed
        case calibrationReminder, calibrationDone, topUpDone, dischargeDone, heat, info, unplugForCalibration
    }
    public var id: Int
    public var date: Date
    public var kind: Kind
    public var message: String
    public init(id: Int, date: Date, kind: Kind, message: String) {
        self.id = id; self.date = date; self.kind = kind; self.message = message
    }
}

public enum Scheduler {
    public static let window: TimeInterval = 5 * 60

    public static func lastOccurrence(of r: ScheduleRule, before now: Date, calendar cal: Calendar = .current) -> Date? {
        func at(_ day: Date) -> Date? { cal.date(bySettingHour: r.hour, minute: r.minute, second: 0, of: day) }
        switch r.repeatRule {
        case .weekly(let wd):
            let back = (cal.component(.weekday, from: now) - wd + 7) % 7
            guard let day = cal.date(byAdding: .day, value: -back, to: now), let c = at(day) else { return nil }
            return c <= now ? c : cal.date(byAdding: .day, value: -7, to: c)
        case .monthly(let d):
            func inMonth(_ ref: Date) -> Date? {
                guard let range = cal.range(of: .day, in: .month, for: ref) else { return nil }
                var comps = cal.dateComponents([.year, .month], from: ref)
                comps.day = min(d, range.count)
                return cal.date(from: comps).flatMap(at)
            }
            guard let c = inMonth(now) else { return nil }
            if c <= now { return c }
            return cal.date(byAdding: .month, value: -1, to: now).flatMap(inMonth)
        }
    }

    public enum Outcome: Equatable, Sendable { case run, missed, none }

    public static func check(_ rules: [ScheduleRule], now: Date, calendar: Calendar = .current) -> ([ScheduleRule], [(ScheduleRule, Outcome)]) {
        var out = rules
        var results: [(ScheduleRule, Outcome)] = []
        for i in out.indices where out[i].enabled {
            guard let occ = lastOccurrence(of: out[i], before: now, calendar: calendar) else { continue }
            if let last = out[i].lastRun, last >= occ { continue }
            if out[i].lastRun == nil && now.timeIntervalSince(occ) > window { out[i].lastRun = occ; continue }
            let outcome: Outcome = now.timeIntervalSince(occ) <= window ? .run : .missed
            out[i].lastRun = occ
            out[i].missed = outcome == .missed
            results.append((out[i], outcome))
        }
        return (out, results)
    }
}
