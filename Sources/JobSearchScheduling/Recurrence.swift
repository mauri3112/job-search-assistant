import Foundation
import JobSearchDomain

public enum JobSearchSchedulingModule {}

public struct ScheduleRecurrence: Sendable {
    public init() {}

    /// Returns the first occurrence strictly after `date` in the schedule's local time zone.
    /// Spring-forward gaps use the next valid local time and repeated times use the first instance.
    public func nextOccurrence(after date: Date, for schedule: SearchSchedule) -> Date? {
        guard schedule.isEnabled,
            let timeZone = TimeZone(identifier: schedule.timeZoneIdentifier)
        else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let start = calendar.startOfDay(for: date)

        // Eight days includes the same weekday in the following week when today's time has passed.
        for offset in 0...8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                let weekday = Weekday(rawValue: calendar.component(.weekday, from: day)),
                schedule.weekdays.contains(weekday)
            else { continue }
            let anchor = day.addingTimeInterval(-1)
            var components = DateComponents()
            components.calendar = calendar
            components.timeZone = timeZone
            components.hour = schedule.localTime.hour
            components.minute = schedule.localTime.minute
            components.second = 0
            guard
                let candidate = calendar.nextDate(
                    after: anchor,
                    matching: components,
                    matchingPolicy: .nextTime,
                    repeatedTimePolicy: .first,
                    direction: .forward
                ), candidate > date
            else { continue }

            // `.nextTime` resolves a missing wall-clock time later on the same civil day.
            let expectedDay = calendar.dateComponents([.era, .year, .month, .day], from: day)
            let actualDay = calendar.dateComponents([.era, .year, .month, .day], from: candidate)
            guard expectedDay == actualDay else { continue }
            return candidate
        }
        return nil
    }
}

public struct DueSearch: Codable, Hashable, Sendable {
    public var scheduleID: ScheduleID
    public var configurationID: SearchConfigurationID
    public var dueAt: Date
    public var trigger: SearchRunTrigger

    public init(
        scheduleID: ScheduleID, configurationID: SearchConfigurationID,
        dueAt: Date, trigger: SearchRunTrigger
    ) {
        self.scheduleID = scheduleID
        self.configurationID = configurationID
        self.dueAt = dueAt
        self.trigger = trigger
    }
}

public struct DueSearchPlanner: Sendable {
    public var recurrence: ScheduleRecurrence
    public var catchUpTolerance: TimeInterval

    public init(recurrence: ScheduleRecurrence = .init(), catchUpTolerance: TimeInterval = 300) {
        self.recurrence = recurrence
        self.catchUpTolerance = max(0, catchUpTolerance)
    }

    /// Returns at most one occurrence, even if multiple runs were missed while the Mac was asleep.
    public func dueSearch(for schedule: SearchSchedule, now: Date) -> DueSearch? {
        guard schedule.isEnabled else { return nil }
        let baseline = max(schedule.createdAt.addingTimeInterval(-0.001), schedule.lastSuccessfulRunAt ?? .distantPast)
        guard let dueAt = recurrence.nextOccurrence(after: baseline, for: schedule), dueAt <= now else { return nil }
        let trigger: SearchRunTrigger = now.timeIntervalSince(dueAt) > catchUpTolerance ? .catchUp : .scheduled
        return DueSearch(
            scheduleID: schedule.id, configurationID: schedule.configurationID,
            dueAt: dueAt, trigger: trigger
        )
    }
}
