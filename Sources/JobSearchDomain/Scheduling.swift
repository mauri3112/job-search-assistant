import Foundation

public enum Weekday: Int, Codable, CaseIterable, Hashable, Sendable {
    case sunday = 1
    case monday, tuesday, wednesday, thursday, friday, saturday
}

public struct LocalTime: Codable, Hashable, Sendable {
    public var hour: Int
    public var minute: Int

    public init(hour: Int, minute: Int) throws {
        guard (0...23).contains(hour) else {
            throw DomainError.invalidValue(field: "hour", reason: "must be between 0 and 23")
        }
        guard (0...59).contains(minute) else {
            throw DomainError.invalidValue(field: "minute", reason: "must be between 0 and 59")
        }
        self.hour = hour
        self.minute = minute
    }
}

public struct SearchSchedule: Codable, Hashable, Sendable, Identifiable {
    public var id: ScheduleID
    public var configurationID: SearchConfigurationID
    public var weekdays: Set<Weekday>
    public var localTime: LocalTime
    public var timeZoneIdentifier: String
    public var isEnabled: Bool
    public var createdAt: Date
    public var lastSuccessfulRunAt: Date?
    public var updatedAt: Date

    public init(
        id: ScheduleID = .init(), configurationID: SearchConfigurationID,
        weekdays: Set<Weekday>, localTime: LocalTime,
        timeZoneIdentifier: String, isEnabled: Bool = true,
        createdAt: Date = .now, lastSuccessfulRunAt: Date? = nil, updatedAt: Date = .now
    ) throws {
        guard !weekdays.isEmpty else {
            throw DomainError.invalidValue(field: "weekdays", reason: "select at least one day")
        }
        guard TimeZone(identifier: timeZoneIdentifier) != nil else {
            throw DomainError.invalidValue(field: "timeZoneIdentifier", reason: "unknown time zone")
        }
        self.id = id
        self.configurationID = configurationID
        self.weekdays = weekdays
        self.localTime = localTime
        self.timeZoneIdentifier = timeZoneIdentifier
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.lastSuccessfulRunAt = lastSuccessfulRunAt
        self.updatedAt = updatedAt
    }
}

public struct UsageEvent: Codable, Hashable, Sendable, Identifiable {
    public var id: UsageEventID
    public var operation: String
    public var model: String
    public var usage: TokenUsage
    public var occurredAt: Date
    public var searchRunID: SearchRunID?
    public var jobID: JobID?

    public init(
        id: UsageEventID = .init(), operation: String, model: String,
        usage: TokenUsage, occurredAt: Date = .now,
        searchRunID: SearchRunID? = nil, jobID: JobID? = nil
    ) {
        self.id = id
        self.operation = operation
        self.model = model
        self.usage = usage
        self.occurredAt = occurredAt
        self.searchRunID = searchRunID
        self.jobID = jobID
    }
}

public struct OperationLease: Codable, Hashable, Sendable, Identifiable {
    public var id: OperationLeaseID
    public var name: String
    public var owner: String
    public var acquiredAt: Date
    public var expiresAt: Date

    public init(
        id: OperationLeaseID = .init(), name: String, owner: String,
        acquiredAt: Date, expiresAt: Date
    ) {
        self.id = id
        self.name = name
        self.owner = owner
        self.acquiredAt = acquiredAt
        self.expiresAt = expiresAt
    }
}
