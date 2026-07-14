import Foundation
import JobSearchDomain

public protocol DocumentPersisting: Sendable {
    func save(_ document: Document) async throws
    func document(id: DocumentID) async throws -> Document?
    func allDocuments() async throws -> [Document]
    func replacePages(_ pages: [DocumentPage], for documentID: DocumentID) async throws
}

public protocol ProfilePersisting: Sendable {
    func saveVersion(_ version: ProfileVersion) async throws
    func currentVersion() async throws -> ProfileVersion?
    func version(id: ProfileVersionID) async throws -> ProfileVersion?
    func history() async throws -> [ProfileVersion]
    func saveProposal(_ proposal: ProfilePatchProposal) async throws
    func apply(
        proposalID: PatchProposalID,
        selectedOperationIDs: Set<PatchOperationID>,
        confirmedConflictOperationIDs: Set<PatchOperationID>,
        changeSummary: String?
    ) async throws -> ProfileVersion
}

public protocol JobPersisting: Sendable {
    func upsert(_ listing: JobListing) async throws -> JobListing
    func job(id: JobID) async throws -> JobListing?
    func allJobs() async throws -> [JobListing]
}

public protocol LeasePersisting: Sendable {
    func acquire(name: String, owner: String, duration: TimeInterval, now: Date) async throws -> OperationLease?
    func release(name: String, owner: String) async throws
}

public protocol SchedulePersisting: Sendable {
    func save(_ schedule: SearchSchedule) async throws
    func enabledSchedules() async throws -> [SearchSchedule]
    func markSuccessful(id: ScheduleID, at date: Date) async throws
}
