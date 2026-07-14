import Foundation
import JobSearchDomain
import JobSearchPersistence

/// Deliberately exposes only discovery/analysis work to the scheduler target.
public protocol ScheduledSearchExecuting: Sendable {
    func runSearch(configurationID: SearchConfigurationID, trigger: SearchRunTrigger) async throws
}

public protocol Scheduler: Sendable {
    func runDueSearches(at date: Date) async -> [ScheduledExecutionResult]
}

public struct ScheduledExecutionResult: Sendable, Equatable {
    public var dueSearch: DueSearch
    public var outcome: Outcome

    public enum Outcome: Sendable, Equatable {
        case completed
        case skippedLeaseHeld
        case failed(String)
    }

    public init(dueSearch: DueSearch, outcome: Outcome) {
        self.dueSearch = dueSearch
        self.outcome = outcome
    }
}

public actor SearchScheduleCoordinator: Scheduler {
    private let schedules: any SchedulePersisting
    private let leases: any LeasePersisting
    private let executor: any ScheduledSearchExecuting
    private let planner: DueSearchPlanner
    private let owner: String
    private let leaseDuration: TimeInterval

    public init(
        schedules: any SchedulePersisting,
        leases: any LeasePersisting,
        executor: any ScheduledSearchExecuting,
        planner: DueSearchPlanner = .init(),
        owner: String = UUID().uuidString,
        leaseDuration: TimeInterval = 30 * 60
    ) {
        self.schedules = schedules
        self.leases = leases
        self.executor = executor
        self.planner = planner
        self.owner = owner
        self.leaseDuration = leaseDuration
    }

    public func runDueSearches(at date: Date = .now) async -> [ScheduledExecutionResult] {
        let available: [SearchSchedule]
        do {
            available = try await schedules.enabledSchedules()
        } catch {
            return []
        }
        let dueSearches = available.compactMap { planner.dueSearch(for: $0, now: date) }
        var results: [ScheduledExecutionResult] = []
        for due in dueSearches {
            let leaseName = "scheduled-search:\(due.scheduleID.description)"
            do {
                guard
                    try await leases.acquire(
                        name: leaseName, owner: owner, duration: leaseDuration, now: date
                    ) != nil
                else {
                    results.append(.init(dueSearch: due, outcome: .skippedLeaseHeld))
                    continue
                }
                do {
                    try await executor.runSearch(configurationID: due.configurationID, trigger: due.trigger)
                    try await schedules.markSuccessful(id: due.scheduleID, at: date)
                    results.append(.init(dueSearch: due, outcome: .completed))
                } catch {
                    results.append(.init(dueSearch: due, outcome: .failed(String(describing: error))))
                }
                try? await leases.release(name: leaseName, owner: owner)
            } catch {
                results.append(.init(dueSearch: due, outcome: .failed(String(describing: error))))
            }
        }
        return results
    }
}
