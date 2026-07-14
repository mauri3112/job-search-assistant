import Foundation
import JobSearchDomain
import XCTest

@testable import JobSearchPersistence

final class RepositoryTests: XCTestCase {
    private func makeDatabase() throws -> (AppDatabase, URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("JobSearchPersistenceTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("test.sqlite")
        return (try AppDatabase(path: url.path), directory)
    }

    func testProfileProposalAppliesAsNewImmutableVersion() async throws {
        let (database, directory) = try makeDatabase()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = ProfileRepository(database: database)
        let original = ProfileVersion(
            snapshot: ProfileSnapshot(fields: [
                "headline": ProfileFieldValue(value: .string("Designer"), authority: .extractedFact)
            ]))
        try await repository.saveVersion(original)
        let operation = ProfilePatchOperation(
            fieldKey: "headline", proposedValue: .string("Product Designer"), authority: .userCorrection
        )
        let proposal = ProfilePatchProposal(baseVersionID: original.id, operations: [operation])
        try await repository.saveProposal(proposal)

        let applied = try await repository.apply(
            proposalID: proposal.id, selectedOperationIDs: [operation.id],
            confirmedConflictOperationIDs: [], changeSummary: "Correct title"
        )
        let history = try await repository.history()

        XCTAssertEqual(applied.parentID, original.id)
        XCTAssertEqual(applied.snapshot.fields["headline"]?.value, .string("Product Designer"))
        XCTAssertEqual(history.count, 2)
        let persistedOriginal = try await repository.version(id: original.id)
        XCTAssertEqual(persistedOriginal?.snapshot.fields["headline"]?.value, .string("Designer"))
    }

    func testStaleProposalRollsBackWithoutCreatingVersion() async throws {
        let (database, directory) = try makeDatabase()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = ProfileRepository(database: database)
        let old = ProfileVersion()
        try await repository.saveVersion(old)
        let proposal = ProfilePatchProposal(baseVersionID: old.id, operations: [])
        try await repository.saveProposal(proposal)
        try await repository.saveVersion(ProfileVersion(parentID: old.id))

        do {
            _ = try await repository.apply(
                proposalID: proposal.id, selectedOperationIDs: [],
                confirmedConflictOperationIDs: [], changeSummary: nil
            )
            XCTFail("Expected stale proposal failure")
        } catch let error as DomainError {
            guard case .staleVersion = error else { return XCTFail("Unexpected error: \(error)") }
        }
        let history = try await repository.history()
        XCTAssertEqual(history.count, 2)
    }

    func testJobDeduplicationPreservesUserManagedState() async throws {
        let (database, directory) = try makeDatabase()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = JobRepository(database: database)
        let original = JobListing(
            canonicalURL: URL(string: "https://jobs.example/one")!, title: "Engineer",
            company: "Example", location: "Berlin", summary: "Old"
        )
        let inserted = try await repository.upsert(original)
        try await repository.updateUserState(
            id: inserted.id, status: .applied, isFavorite: true, notes: "Follow up"
        )
        let duplicate = JobListing(
            canonicalURL: URL(string: "https://mirror.example/two")!, title: "ENGINEER",
            company: "example", location: "Berlin", summary: "Fresh details"
        )

        let merged = try await repository.upsert(duplicate)

        XCTAssertEqual(merged.id, inserted.id)
        XCTAssertEqual(merged.summary, "Fresh details")
        XCTAssertEqual(merged.status, .applied)
        XCTAssertTrue(merged.isFavorite)
        XCTAssertEqual(merged.notes, "Follow up")
        let jobs = try await repository.allJobs()
        XCTAssertEqual(jobs.count, 1)
    }

    func testLeaseIsExclusiveUntilExpiryAndOwnerScopedOnRelease() async throws {
        let (database, directory) = try makeDatabase()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = OperationLeaseRepository(database: database)
        let now = Date(timeIntervalSince1970: 1_000)

        let first = try await repository.acquire(name: "search", owner: "app", duration: 60, now: now)
        let blocked = try await repository.acquire(name: "search", owner: "helper", duration: 60, now: now)
        XCTAssertNotNil(first)
        XCTAssertNil(blocked)
        try await repository.release(name: "search", owner: "wrong-owner")
        let stillBlocked = try await repository.acquire(name: "search", owner: "helper", duration: 60, now: now)
        let afterExpiry = try await repository.acquire(
            name: "search", owner: "helper", duration: 60, now: now.addingTimeInterval(61)
        )
        XCTAssertNil(stillBlocked)
        XCTAssertNotNil(afterExpiry)
    }

    func testUsageAggregationTracksAllResponseTokenCategories() async throws {
        let (database, directory) = try makeDatabase()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = UsageRepository(database: database)
        try await repository.record(
            UsageEvent(
                operation: "analysis", model: "test",
                usage: TokenUsage(inputTokens: 10, cachedInputTokens: 4, outputTokens: 5, reasoningTokens: 2)
            ))
        try await repository.record(
            UsageEvent(
                operation: "search", model: "test",
                usage: TokenUsage(inputTokens: 20, cachedInputTokens: 3, outputTokens: 7, reasoningTokens: 1)
            ))

        let total = try await repository.totalUsage()
        XCTAssertEqual(total.inputTokens, 30)
        XCTAssertEqual(total.cachedInputTokens, 7)
        XCTAssertEqual(total.outputTokens, 12)
        XCTAssertEqual(total.reasoningTokens, 3)
        XCTAssertEqual(total.totalTokens, 42)
    }
}
