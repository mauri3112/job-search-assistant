import AppKit
import CryptoKit
import Foundation
import JobSearchAI
import JobSearchDiscovery
import JobSearchDomain
import JobSearchPersistence
import JobSearchPlatform
import JobSearchScheduling
import UserNotifications

actor SchedulerRuntime {
    private let coordinator: SearchScheduleCoordinator

    private init(coordinator: SearchScheduleCoordinator) {
        self.coordinator = coordinator
    }

    static func make() throws -> SchedulerRuntime {
        let appGroup =
            Bundle.main.object(forInfoDictionaryKey: "JSAAppGroupIdentifier") as? String
            ?? "group.com.mauricio.JobSearchAssistant"
        let container = try ManagedContainerSelector(
            applicationIdentifier: "com.mauricio.JobSearchAssistant",
            appGroupIdentifier: appGroup
        ).select()
        let databaseURL = container.rootURL.appendingPathComponent(
            "JobSearchAssistant.sqlite",
            isDirectory: false
        )
        let database = try AppDatabase(path: databaseURL.path)
        let executor = LiveScheduledSearchExecutor(database: database)
        return SchedulerRuntime(
            coordinator: SearchScheduleCoordinator(
                schedules: ScheduleRepository(database: database),
                leases: OperationLeaseRepository(database: database),
                executor: executor,
                owner: "helper-\(ProcessInfo.processInfo.processIdentifier)"
            )
        )
    }

    func runDueSearches() async -> Bool {
        let results = await coordinator.runDueSearches(at: .now)
        guard !results.isEmpty else { return true }
        let completed = results.filter { $0.outcome == .completed }.count
        let failed = results.count - completed
        await postNotification(completed: completed, failed: failed)
        return failed == 0
    }

    private func postNotification(completed: Int, failed: Int) async {
        let content = UNMutableNotificationContent()
        content.title = "Scheduled job search finished"
        content.body =
            failed == 0
            ? "Completed \(completed) scheduled search\(completed == 1 ? "" : "es")."
            : "Completed \(completed); \(failed) could not finish. Open the app for details."
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "scheduled-search-\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }
}

private actor LiveScheduledSearchExecutor: ScheduledSearchExecuting {
    private let searches: SearchRepository
    private let profiles: ProfileRepository
    private let jobs: JobRepository
    private let analyses: AnalysisRepository
    private let usage: UsageRepository
    private let credentials: KeychainCredentialStore

    init(database: AppDatabase) {
        searches = SearchRepository(database: database)
        profiles = ProfileRepository(database: database)
        jobs = JobRepository(database: database)
        analyses = AnalysisRepository(database: database)
        usage = UsageRepository(database: database)
        let accessGroup = Bundle.main.object(forInfoDictionaryKey: "JSAKeychainAccessGroup") as? String
        credentials = KeychainCredentialStore(
            service: "com.mauricio.JobSearchAssistant",
            accessGroup: accessGroup
        )
    }

    func runSearch(
        configurationID: SearchConfigurationID,
        trigger: SearchRunTrigger
    ) async throws {
        guard let configuration = try await searches.configuration(id: configurationID),
            configuration.isEnabled
        else {
            throw SchedulerRuntimeError.configurationUnavailable
        }
        guard let profile = try await profiles.currentVersion() else {
            throw SchedulerRuntimeError.profileUnavailable
        }
        guard let secret = try await credentials.read(account: "openai-api-key"),
            let apiKey = String(data: secret, encoding: .utf8),
            !apiKey.isEmpty
        else {
            throw SchedulerRuntimeError.credentialUnavailable
        }

        let client = OpenAIResponsesClient { apiKey }
        let structured = StructuredOutputService(provider: client)
        let hostedProvider = OpenAIWebJobDiscoveryProvider(
            structuredOutput: structured,
            model: SchedulerConfiguration.model
        )
        let fetcher = URLSessionJobPageFetcher()
        let configuredProviders: [any JobDiscoveryProvider] =
            try await searches
            .sources(configurationID: configurationID)
            .compactMap { source in
                guard source.kind == .configuredWebsite, let url = source.baseURL else { return nil }
                return ConfiguredSourceDiscoveryProvider(
                    source: ConfiguredJobSource(name: source.name, url: url),
                    fetcher: fetcher
                )
            }
        let providers: [any JobDiscoveryProvider] = [hostedProvider] + configuredProviders
        let profileJSON = try String(
            decoding: JSONEncoder().encode(profile.snapshot),
            as: UTF8.self
        )
        let analyzer = OpenAIJobAnalyzer(
            structuredOutput: structured,
            model: SchedulerConfiguration.model,
            confirmedProfile: profileJSON,
            cvOptions: []
        )
        let coordinator = SearchRunCoordinator(
            providers: providers,
            fetcher: fetcher,
            analyzer: analyzer
        )
        let runID = SearchRunID()
        var run = SearchRun(
            id: runID,
            configurationID: configurationID,
            trigger: trigger,
            status: .running
        )
        try await searches.save(run: run)

        do {
            let stream = try await coordinator.start(
                plan: SearchPlan(
                    queries: [configuration.query],
                    locations: configuration.locations,
                    maximumResults: 25
                )
            )
            for try await event in stream {
                switch event {
                case .candidateStarted(let candidate):
                    let checkpoint = SearchCandidate(
                        runID: runID,
                        url: candidate.url,
                        title: candidate.probableTitle,
                        company: candidate.probableCompany,
                        provenance: candidate.source
                    )
                    try await searches.checkpoint(
                        candidate: checkpoint,
                        normalizedURL: candidate.url.absoluteString
                    )
                case .analyzed(_, let extracted, let result):
                    let listing = try await jobs.upsert(Self.listing(from: extracted))
                    try await analyses.save(
                        Self.analysis(from: result, listing: listing, profile: profile)
                    )
                    try await usage.record(
                        UsageEvent(
                            operation: "scheduled_job_analysis",
                            model: result.model,
                            usage: Self.tokenUsage(from: result.usage),
                            searchRunID: runID,
                            jobID: listing.id
                        )
                    )
                    run.analyzedCount += 1
                case .candidatesDiscovered(let count):
                    run.discoveredCount = count
                case .providerFailed(let name, let message):
                    try await searches.recordSourceError(
                        runID: runID,
                        sourceID: nil,
                        code: "provider_failed",
                        message: "\(name): \(message)"
                    )
                case .completed(let summary):
                    run.status = summary.errors == 0 ? .completed : .partial
                    run.finishedAt = summary.finishedAt
                    run.errorSummary = summary.errors == 0 ? nil : "\(summary.errors) item or source errors"
                case .cancelled(let summary):
                    run.status = .cancelled
                    run.finishedAt = summary.finishedAt
                case .started, .providerStarted, .candidateSkipped:
                    break
                }
                try await searches.save(run: run)
            }
        } catch {
            run.status = error is CancellationError ? .cancelled : .failed
            run.finishedAt = .now
            run.errorSummary = String(describing: error)
            try? await searches.save(run: run)
            throw error
        }
    }

    private static func listing(from job: ExtractedJob) -> JobSearchDomain.JobListing {
        let contentHash = SHA256.hash(data: Data(job.descriptionText.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
        return JobSearchDomain.JobListing(
            canonicalURL: job.canonicalURL,
            externalID: job.externalJobID,
            title: job.title ?? "Untitled role",
            company: job.company ?? "Unknown company",
            location: job.location,
            summary: String(job.descriptionText.prefix(2_000)),
            contentHash: contentHash
        )
    }

    private static func analysis(
        from result: JobAnalysisResult,
        listing: JobSearchDomain.JobListing,
        profile: ProfileVersion
    ) -> JobSearchDomain.JobAnalysis {
        let dimensions = result.fit.dimensions.map { assessment in
            JobSearchDomain.FitDimension(
                kind: domainDimension(assessment.dimension),
                score: assessment.score,
                status: domainStatus(assessment.status),
                rationale: (assessment.positiveEvidence + assessment.missingEvidence + assessment.uncertainties)
                    .joined(separator: " "),
                isConfirmedHardConflict: false
            )
        }
        let requirements = result.requirements.enumerated().map { index, requirement in
            JobSearchDomain.ApplicationRequirement(
                jobID: listing.id,
                kind: requirementKind(requirement.documentType),
                label: requirement.documentType,
                isRequired: requirement.necessity == .required,
                sourceText: requirement.evidence,
                sortOrder: requirement.order ?? index
            )
        }
        return JobSearchDomain.JobAnalysis(
            jobID: listing.id,
            profileVersionID: profile.id,
            fit: JobSearchDomain.FitScoreCalculator.calculate(dimensions: dimensions),
            requirements: requirements,
            selectedDocumentID: result.recommendedCVID.flatMap(DocumentID.init),
            selectionRationale: result.recommendedCVRationale,
            model: result.model,
            promptVersion: result.promptVersion,
            schemaVersion: 1,
            tokenUsage: tokenUsage(from: result.usage)
        )
    }

    private static func tokenUsage(from usage: LLMUsage) -> JobSearchDomain.TokenUsage {
        JobSearchDomain.TokenUsage(
            inputTokens: usage.inputTokens,
            cachedInputTokens: usage.cachedInputTokens,
            outputTokens: usage.outputTokens,
            reasoningTokens: usage.reasoningTokens,
            totalTokens: usage.totalTokens
        )
    }

    private static func domainDimension(
        _ kind: JobSearchDiscovery.FitDimensionKind
    ) -> JobSearchDomain.FitDimensionKind {
        switch kind {
        case .roleTasks: .roleAndTasks
        case .requiredSkills: .requiredSkills
        case .preferredSkills: .preferredSkills
        case .experienceSeniority: .experienceAndSeniority
        case .domain: .domain
        case .education: .education
        case .language: .language
        case .locationRemote: .locationAndRemote
        case .employmentConditions: .employmentConditions
        case .candidatePreferences: .candidatePreferences
        }
    }

    private static func domainStatus(
        _ status: JobSearchDiscovery.FitDimensionStatus
    ) -> JobSearchDomain.FitDimensionStatus {
        switch status {
        case .match: .matched
        case .partial: .partial
        case .mismatch: .conflict
        case .unknown: .unknown
        }
    }

    private static func requirementKind(_ value: String) -> RequirementKind {
        let normalized = value.lowercased()
        if normalized.contains("cover") { return .coverLetter }
        if normalized.contains("motivation") { return .motivationLetter }
        if normalized.contains("cv") || normalized.contains("resume") { return .curriculumVitae }
        if normalized.contains("certificate") { return .certificate }
        if normalized.contains("recommend") { return .recommendation }
        if normalized.contains("portfolio") { return .portfolio }
        return .other
    }
}

private enum SchedulerConfiguration {
    static let model =
        Bundle.main.object(forInfoDictionaryKey: "JSADefaultOpenAIModel") as? String
        ?? "gpt-5.6-terra"
}

private enum SchedulerRuntimeError: LocalizedError {
    case configurationUnavailable
    case profileUnavailable
    case credentialUnavailable

    var errorDescription: String? {
        switch self {
        case .configurationUnavailable: "The scheduled search configuration is unavailable."
        case .profileUnavailable: "Create a profile before running scheduled analysis."
        case .credentialUnavailable: "The shared OpenAI API key is unavailable."
        }
    }
}
