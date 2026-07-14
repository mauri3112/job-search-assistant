import Foundation
import JobSearchAI
import JobSearchApplications
import JobSearchDiscovery
import JobSearchDocuments
import JobSearchDomain
import JobSearchPersistence
import JobSearchPlatform
import JobSearchScheduling

guard JobSearchDomainModule.schemaVersion == 1 else {
    fatalError("Unexpected domain schema version")
}

_ = JobSearchPersistenceModule.self
_ = JobSearchPlatformModule.self
_ = ModelCapabilityManifest.current
_ = JobSearchDocumentsModule.self
_ = URLCanonicalizer()
_ = JobSearchApplicationsModule.self
_ = JobSearchSchedulingModule.self

let trackedURL = URL(string: "https://EXAMPLE.com/jobs/42/?utm_source=test&b=2&a=1#details")!
guard URLCanonicalizer().canonicalize(trackedURL)?.absoluteString == "https://example.com/jobs/42?a=1&b=2" else {
    fatalError("URL canonicalization validation failed")
}

do {
    try PublicURLPolicy().validate(URL(string: "https://example.com/jobs")!)
} catch {
    fatalError("Public URL validation rejected a valid source: \(error)")
}

let fit = OpenAIJobAnalyzer.aggregate(
    dimensions: [
        FitDimensionAssessment(dimension: .roleTasks, status: .match, score: 100),
        FitDimensionAssessment(dimension: .requiredSkills, status: .mismatch, score: 0),
        FitDimensionAssessment(dimension: .education, status: .unknown, score: nil),
    ],
    dealBreakers: [],
    explanation: "validation"
)
guard fit.overall == 50, fit.knownEvidenceCoverage == 40 else {
    fatalError("Fit aggregation validation failed")
}

for prompt in PromptKind.allCases {
    guard (try? PromptCatalog().load(prompt).protectedInstructions.isEmpty) == false else {
        fatalError("Prompt resource validation failed for \(prompt.rawValue)")
    }
}

let validationDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(
    "JobSearchValidation-\(UUID().uuidString)",
    isDirectory: true
)
try FileManager.default.createDirectory(at: validationDirectory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: validationDirectory) }

let database = try AppDatabase(
    path: validationDirectory.appendingPathComponent("validation.sqlite").path
)
let profiles = ProfileRepository(database: database)
let original = ProfileVersion(
    snapshot: ProfileSnapshot(fields: [
        "headline": ProfileFieldValue(value: .string("Designer"), authority: .extractedFact)
    ]))
try await profiles.saveVersion(original)
let operation = ProfilePatchOperation(
    fieldKey: "headline",
    proposedValue: .string("Product Designer"),
    authority: .userCorrection
)
let proposal = ProfilePatchProposal(baseVersionID: original.id, operations: [operation])
try await profiles.saveProposal(proposal)
let applied = try await profiles.apply(
    proposalID: proposal.id,
    selectedOperationIDs: [operation.id],
    confirmedConflictOperationIDs: [],
    changeSummary: "Validation"
)
guard applied.parentID == original.id,
    applied.snapshot.fields["headline"]?.value == .string("Product Designer"),
    try await profiles.history().count == 2
else {
    fatalError("Profile persistence validation failed")
}

let leases = OperationLeaseRepository(database: database)
let validationDate = Date(timeIntervalSince1970: 1_000)
guard
    try await leases.acquire(
        name: "validation",
        owner: "first",
        duration: 60,
        now: validationDate
    ) != nil,
    try await leases.acquire(
        name: "validation",
        owner: "second",
        duration: 60,
        now: validationDate
    ) == nil
else {
    fatalError("Cross-process lease validation failed")
}

let schedule = try SearchSchedule(
    configurationID: .init(),
    weekdays: Set(Weekday.allCases),
    localTime: LocalTime(hour: 8, minute: 0),
    timeZoneIdentifier: "Europe/Berlin",
    createdAt: Date(timeIntervalSince1970: 0)
)
guard DueSearchPlanner().dueSearch(for: schedule, now: .now) != nil else {
    fatalError("Schedule catch-up validation failed")
}

print("JobSearchKit validation passed")
