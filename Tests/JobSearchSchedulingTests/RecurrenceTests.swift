import Foundation
import JobSearchDomain
import JobSearchPersistence
import XCTest

@testable import JobSearchScheduling

final class RecurrenceTests: XCTestCase {
    private let berlin = TimeZone(identifier: "Europe/Berlin")!

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        return calendar.date(
            from: DateComponents(
                timeZone: berlin, year: year, month: month, day: day, hour: hour, minute: minute
            ))!
    }

    private func schedule(
        weekdays: Set<Weekday>, hour: Int, minute: Int, createdAt: Date,
        lastSuccessfulRunAt: Date? = nil
    ) throws -> SearchSchedule {
        try SearchSchedule(
            configurationID: .init(), weekdays: weekdays,
            localTime: LocalTime(hour: hour, minute: minute),
            timeZoneIdentifier: berlin.identifier, createdAt: createdAt,
            lastSuccessfulRunAt: lastSuccessfulRunAt
        )
    }

    func testSpringForwardGapUsesNextValidTimeOnSameDay() throws {
        let value = try schedule(
            weekdays: [.sunday], hour: 2, minute: 30,
            createdAt: date(2026, 3, 28, 12, 0)
        )
        let next = ScheduleRecurrence().nextOccurrence(
            after: date(2026, 3, 28, 12, 0), for: value
        )!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = berlin
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: next)

        XCTAssertEqual(components.year, 2026)
        XCTAssertEqual(components.month, 3)
        XCTAssertEqual(components.day, 29)
        XCTAssertEqual(components.hour, 3)
        XCTAssertEqual(components.minute, 0)
    }

    func testRepeatedFallBackTimeUsesFirstOccurrence() throws {
        let value = try schedule(
            weekdays: [.sunday], hour: 2, minute: 30,
            createdAt: date(2026, 10, 24, 12, 0)
        )
        let next = ScheduleRecurrence().nextOccurrence(
            after: date(2026, 10, 24, 12, 0), for: value
        )!

        XCTAssertEqual(berlin.secondsFromGMT(for: next), 7_200)
    }

    func testCatchUpPlannerReturnsOnlyOneMissedRun() throws {
        let value = try schedule(
            weekdays: Set(Weekday.allCases), hour: 8, minute: 0,
            createdAt: date(2026, 7, 1, 0, 0),
            lastSuccessfulRunAt: date(2026, 7, 1, 8, 0)
        )
        let due = DueSearchPlanner().dueSearch(for: value, now: date(2026, 7, 14, 12, 0))

        XCTAssertNotNil(due)
        XCTAssertEqual(due?.trigger, .catchUp)
        XCTAssertEqual(due?.dueAt, date(2026, 7, 2, 8, 0))
    }

    func testNoRunIsDueBeforeScheduledTime() throws {
        let value = try schedule(
            weekdays: [.tuesday], hour: 18, minute: 0,
            createdAt: date(2026, 7, 14, 8, 0)
        )
        XCTAssertNil(DueSearchPlanner().dueSearch(for: value, now: date(2026, 7, 14, 17, 59)))
    }
}

private actor FakeScheduleStore: SchedulePersisting {
    var schedules: [SearchSchedule]
    var completed: [ScheduleID] = []

    init(_ schedules: [SearchSchedule]) { self.schedules = schedules }
    func save(_ schedule: SearchSchedule) { schedules.append(schedule) }
    func enabledSchedules() -> [SearchSchedule] { schedules.filter(\.isEnabled) }
    func markSuccessful(id: ScheduleID, at date: Date) { completed.append(id) }
}

private actor FakeLeaseStore: LeasePersisting {
    var held = false
    func acquire(name: String, owner: String, duration: TimeInterval, now: Date) -> OperationLease? {
        guard !held else { return nil }
        held = true
        return OperationLease(name: name, owner: owner, acquiredAt: now, expiresAt: now.addingTimeInterval(duration))
    }
    func release(name: String, owner: String) { held = false }
}

private actor FakeExecutor: ScheduledSearchExecuting {
    var triggers: [SearchRunTrigger] = []
    func runSearch(configurationID: SearchConfigurationID, trigger: SearchRunTrigger) {
        triggers.append(trigger)
    }
}

final class ScheduleCoordinatorTests: XCTestCase {
    func testCoordinatorRunsDiscoveryAndMarksScheduleSuccessful() async throws {
        let zone = TimeZone(identifier: "Europe/Berlin")!
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let created = calendar.date(
            from: DateComponents(
                timeZone: zone, year: 2026, month: 7, day: 13, hour: 0
            ))!
        let now = calendar.date(
            from: DateComponents(
                timeZone: zone, year: 2026, month: 7, day: 14, hour: 12
            ))!
        let schedule = try SearchSchedule(
            configurationID: .init(), weekdays: [.tuesday],
            localTime: LocalTime(hour: 8, minute: 0),
            timeZoneIdentifier: zone.identifier, createdAt: created
        )
        let store = FakeScheduleStore([schedule])
        let leases = FakeLeaseStore()
        let executor = FakeExecutor()
        let coordinator = SearchScheduleCoordinator(
            schedules: store, leases: leases, executor: executor
        )

        let results = await coordinator.runDueSearches(at: now)

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.outcome, .completed)
        let triggers = await executor.triggers
        let completed = await store.completed
        XCTAssertEqual(triggers, [.catchUp])
        XCTAssertEqual(completed, [schedule.id])
    }
}
