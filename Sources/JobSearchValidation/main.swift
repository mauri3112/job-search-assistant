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

print("JobSearchKit validation passed")
