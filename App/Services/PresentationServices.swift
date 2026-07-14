import Foundation

protocol ProfilePresentationService: Sendable {
    func scan(documentIDs: [UUID]) -> AsyncThrowingStream<ProfileScanEvent, any Error>
    func answer(message: String, fields: [ProfileField]) async throws -> (String, [ProfilePatch])
}
protocol JobSearchPresentationService: Sendable {
    func search(query: String, sources: [SearchSource]) -> AsyncThrowingStream<JobSearchEvent, any Error>
}

protocol ApplicationPresentationService: Sendable {
    func makeDraft(for job: JobListing, documents: [ProfileDocument]) async -> PreparationDraft
    func generateLetter(for job: JobListing) async throws -> String
    func build(_ draft: PreparationDraft) -> AsyncThrowingStream<ApplicationBuildEvent, any Error>
}

@MainActor
protocol SettingsPresentationService: Sendable {
    func hasAPIKey() async throws -> Bool
    func saveAPIKey(_ key: String) async throws
    func deleteAPIKey() async throws
    func listModels() async throws -> [String]
    func testConnection(model: String) async throws -> ConnectionProbeSummary
    func schedulingStatus() -> SchedulingRegistrationState
    func setSchedulingEnabled(
        _ enabled: Bool,
        query: String,
        time: Date,
        weekdays: Set<Int>
    ) async throws -> SchedulingRegistrationState
}

struct PresentationServices {
    let profile: any ProfilePresentationService
    let jobSearch: any JobSearchPresentationService
    let applications: any ApplicationPresentationService
    let settings: any SettingsPresentationService

    static let preview = PresentationServices(
        profile: MockProfilePresentationService(),
        jobSearch: MockJobSearchPresentationService(),
        applications: MockApplicationPresentationService(),
        settings: MockSettingsPresentationService()
    )

    @MainActor
    static let live = PresentationServices(
        profile: MockProfilePresentationService(),
        jobSearch: MockJobSearchPresentationService(),
        applications: MockApplicationPresentationService(),
        settings: SystemSettingsPresentationService()
    )
}

struct MockProfilePresentationService: ProfilePresentationService {
    func scan(documentIDs: [UUID]) -> AsyncThrowingStream<ProfileScanEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                continuation.yield(.stage("Extracting document text", progress: 0.2))
                try await Task.sleep(for: .milliseconds(120))
                continuation.yield(.stage("Comparing evidence", progress: 0.62))
                try await Task.sleep(for: .milliseconds(120))
                if documentIDs.count > 2 {
                    continuation.yield(.warning("One older document contains an outdated location."))
                }
                continuation.yield(.stage("Preparing review", progress: 0.9))
                try await Task.sleep(for: .milliseconds(80))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func answer(message: String, fields: [ProfileField]) async throws -> (String, [ProfilePatch]) {
        try await Task.sleep(for: .milliseconds(180))
        let lowered = message.lowercased()
        guard let first = fields.first else {
            return ("Import a CV first, then I can propose profile updates with evidence.", [])
        }
        if lowered.contains("berlin") || lowered.contains("location") {
            let location = fields.first(where: { $0.label == "Location" }) ?? first
            let patch = ProfilePatch(
                fieldID: location.id,
                fieldName: location.label,
                previousValue: location.value,
                proposedValue: "Berlin, Germany",
                evidence: "You explicitly corrected this in chat.",
                isSelected: true,
                conflictsWithConfirmedValue: location.authority == .userConfirmed
            )
            return ("I prepared one correction. Review it before applying it to your profile.", [patch])
        }
        return (
            "Your profile emphasizes product engineering, Swift, and accessible native interfaces. I will keep confirmed facts unchanged unless you approve a correction.",
            []
        )
    }
}

struct MockJobSearchPresentationService: JobSearchPresentationService {
    func search(query: String, sources: [SearchSource]) -> AsyncThrowingStream<JobSearchEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                continuation.yield(.stage("Planning sources", progress: 0.12))
                try await Task.sleep(for: .milliseconds(120))
                continuation.yield(.stage("Discovering public listings", progress: 0.38))
                try await Task.sleep(for: .milliseconds(150))
                if sources.contains(where: { $0.name == "Example Careers" && $0.isEnabled }) {
                    continuation.yield(.warning("Example Careers returned a temporary error; other sources continued."))
                }
                let listing = JobListing.mockNewResult(query: query)
                continuation.yield(.listing(listing))
                continuation.yield(.stage("Analyzing fit", progress: 0.78))
                try await Task.sleep(for: .milliseconds(160))
                continuation.yield(.completed(found: 1, analyzed: 1))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

struct MockApplicationPresentationService: ApplicationPresentationService {
    func makeDraft(for job: JobListing, documents: [ProfileDocument]) async -> PreparationDraft {
        let items =
            documents
            .filter { $0.kind != .photo }
            .map {
                ApplicationDocumentItem(
                    documentID: $0.id,
                    name: $0.name,
                    filename: $0.kind == .cv ? "01_CV.pdf" : "03_\($0.name)",
                    kind: $0.kind,
                    isIncluded: $0.isEnabled
                )
            }
        return PreparationDraft(
            jobID: job.id,
            requirements: job.requirements,
            documents: items,
            drafts: [ApplicationDraft(title: "Cover letter")],
            folderName: "\(job.company) – \(job.title)",
            outputLocation: "~/Documents/Applications"
        )
    }

    func generateLetter(for job: JobListing) async throws -> String {
        try await Task.sleep(for: .milliseconds(220))
        return """
            Dear Hiring Team,

            I am excited to apply for the \(job.title) role at \(job.company). My experience building thoughtful native products and collaborating across disciplines aligns strongly with the role.

            I would welcome the opportunity to discuss how I can contribute to your team.

            Kind regards
            """
    }

    func build(_ draft: PreparationDraft) -> AsyncThrowingStream<ApplicationBuildEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                continuation.yield(.init(stage: "Validating files", progress: 0.18, completedLocation: nil))
                try await Task.sleep(for: .milliseconds(120))
                continuation.yield(.init(stage: "Rendering PDFs", progress: 0.58, completedLocation: nil))
                try await Task.sleep(for: .milliseconds(160))
                continuation.yield(.init(stage: "Finalizing package", progress: 0.9, completedLocation: nil))
                try await Task.sleep(for: .milliseconds(100))
                let location = "\(draft.outputLocation)/\(draft.folderName)"
                continuation.yield(.init(stage: "Ready", progress: 1, completedLocation: location))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

@MainActor
final class MockSettingsPresentationService: SettingsPresentationService {
    private var storedKey: String?
    private var isScheduled = false

    func hasAPIKey() async throws -> Bool {
        storedKey != nil
    }

    func saveAPIKey(_ key: String) async throws {
        storedKey = key
    }

    func deleteAPIKey() async throws {
        storedKey = nil
    }

    func listModels() async throws -> [String] {
        [Branding.defaultOpenAIModel, "gpt-5", "gpt-4.1", "gpt-5-mini"]
    }

    func testConnection(model: String) async throws -> ConnectionProbeSummary {
        guard storedKey != nil else { throw PresentationSettingsError.missingAPIKey }
        try await Task.sleep(for: .milliseconds(180))
        return ConnectionProbeSummary(model: model, availableModelCount: 4, inputTokens: 18, outputTokens: 4)
    }

    func schedulingStatus() -> SchedulingRegistrationState {
        isScheduled ? .enabled : .notRegistered
    }

    func setSchedulingEnabled(
        _ enabled: Bool,
        query: String,
        time: Date,
        weekdays: Set<Int>
    ) async throws -> SchedulingRegistrationState {
        isScheduled = enabled
        return schedulingStatus()
    }
}

enum PresentationSettingsError: LocalizedError {
    case missingAPIKey
    case invalidAPIKey

    var errorDescription: String? {
        switch self {
        case .missingAPIKey: "Save an OpenAI API key before making this request."
        case .invalidAPIKey: "Enter a valid OpenAI API key."
        }
    }
}

extension JobListing {
    static func mockNewResult(query: String) -> JobListing {
        JobListing(
            title: query.isEmpty ? "Senior macOS Engineer" : query,
            company: "Northstar Labs",
            location: "Berlin · Hybrid",
            source: "OpenAI web search",
            publishedAt: .now,
            fitScore: 91,
            summary: "Build a privacy-minded native desktop product with a small, experienced team.",
            dimensions: [
                FitDimension(
                    name: "Role & tasks", score: 95, weight: 20, explanation: "Strong native product overlap."),
                FitDimension(
                    name: "Required skills", score: 92, weight: 20, explanation: "Swift and macOS experience match."),
                FitDimension(name: "Location", score: 85, weight: 7, explanation: "Berlin hybrid is compatible."),
            ],
            requirements: [
                ApplicationRequirement(title: "CV", detail: "PDF, English", isSatisfied: true),
                ApplicationRequirement(title: "Cover letter", detail: "Optional", isRequired: false),
            ]
        )
    }
}
