import Foundation

public enum JobStatus: String, Codable, CaseIterable, Sendable {
    case discovered
    case reviewing
    case preparing
    case applied
    case interviewing
    case offered
    case rejected
    case archived
}

public struct JobListing: Codable, Hashable, Sendable, Identifiable {
    public var id: JobID
    public var canonicalURL: URL
    public var sourceID: SearchSourceID?
    public var externalID: String?
    public var title: String
    public var company: String
    public var location: String?
    public var summary: String?
    public var contentHash: String?
    public var postedAt: Date?
    public var discoveredAt: Date
    public var updatedAt: Date
    public var status: JobStatus
    public var isFavorite: Bool
    public var notes: String

    public init(
        id: JobID = .init(), canonicalURL: URL, sourceID: SearchSourceID? = nil,
        externalID: String? = nil, title: String, company: String, location: String? = nil,
        summary: String? = nil, contentHash: String? = nil, postedAt: Date? = nil,
        discoveredAt: Date = .now, updatedAt: Date = .now, status: JobStatus = .discovered,
        isFavorite: Bool = false, notes: String = ""
    ) {
        self.id = id
        self.canonicalURL = canonicalURL
        self.sourceID = sourceID
        self.externalID = externalID
        self.title = title
        self.company = company
        self.location = location
        self.summary = summary
        self.contentHash = contentHash
        self.postedAt = postedAt
        self.discoveredAt = discoveredAt
        self.updatedAt = updatedAt
        self.status = status
        self.isFavorite = isFavorite
        self.notes = notes
    }

    public var normalizedFingerprint: String {
        [company, title, location ?? ""]
            .map(Self.normalizeFingerprintComponent)
            .joined(separator: "|")
    }

    private static func normalizeFingerprintComponent(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }
}

public enum FitDimensionKind: String, Codable, CaseIterable, Sendable {
    case roleAndTasks
    case requiredSkills
    case preferredSkills
    case experienceAndSeniority
    case domain
    case education
    case language
    case locationAndRemote
    case employmentConditions
    case candidatePreferences
}

public enum FitDimensionStatus: String, Codable, Sendable {
    case matched
    case partial
    case conflict
    case unknown
}

public struct FitDimension: Codable, Hashable, Sendable {
    public var kind: FitDimensionKind
    public var score: Double?
    public var status: FitDimensionStatus
    public var rationale: String
    public var isConfirmedHardConflict: Bool

    public init(
        kind: FitDimensionKind, score: Double?, status: FitDimensionStatus,
        rationale: String, isConfirmedHardConflict: Bool = false
    ) {
        self.kind = kind
        self.score = score.map { min(100, max(0, $0)) }
        self.status = status
        self.rationale = rationale
        self.isConfirmedHardConflict = isConfirmedHardConflict
    }
}

public struct FitRubric: Codable, Hashable, Sendable {
    public static let version1 = FitRubric(
        version: 1,
        weights: [
            .roleAndTasks: 20, .requiredSkills: 20, .preferredSkills: 10,
            .experienceAndSeniority: 15, .domain: 10, .education: 5,
            .language: 7, .locationAndRemote: 7, .employmentConditions: 3,
            .candidatePreferences: 3,
        ])

    public var version: Int
    public var weights: [FitDimensionKind: Double]

    public init(version: Int, weights: [FitDimensionKind: Double]) {
        self.version = version
        self.weights = weights.mapValues { max(0, $0) }
    }
}

public struct FitScore: Codable, Hashable, Sendable {
    public var rubricVersion: Int
    public var overall: Double?
    public var dimensions: [FitDimension]
    public var dealBreakers: [FitDimensionKind]

    public init(
        rubricVersion: Int, overall: Double?, dimensions: [FitDimension],
        dealBreakers: [FitDimensionKind]
    ) {
        self.rubricVersion = rubricVersion
        self.overall = overall
        self.dimensions = dimensions
        self.dealBreakers = dealBreakers
    }
}

public enum FitScoreCalculator {
    public static func calculate(
        dimensions: [FitDimension], rubric: FitRubric = .version1
    ) -> FitScore {
        let latest = Dictionary(dimensions.map { ($0.kind, $0) }, uniquingKeysWith: { _, new in new })
        let scored = latest.values.filter { $0.status != .unknown && $0.score != nil }
        let totalWeight = scored.reduce(0.0) { $0 + (rubric.weights[$1.kind] ?? 0) }
        let weighted = scored.reduce(0.0) {
            $0 + (($1.score ?? 0) * (rubric.weights[$1.kind] ?? 0))
        }
        var overall = totalWeight > 0 ? weighted / totalWeight : nil
        let breakers = latest.values
            .filter(\.isConfirmedHardConflict)
            .map(\.kind)
            .sorted { $0.rawValue < $1.rawValue }
        if !breakers.isEmpty, let value = overall { overall = min(25, value) }
        return FitScore(
            rubricVersion: rubric.version, overall: overall,
            dimensions: FitDimensionKind.allCases.compactMap { latest[$0] }, dealBreakers: breakers
        )
    }
}

public enum RequirementKind: String, Codable, Sendable {
    case curriculumVitae
    case coverLetter
    case motivationLetter
    case certificate
    case recommendation
    case portfolio
    case other
}

public struct ApplicationRequirement: Codable, Hashable, Sendable, Identifiable {
    public var id: RequirementID
    public var jobID: JobID
    public var kind: RequirementKind
    public var label: String
    public var isRequired: Bool
    public var sourceText: String?
    public var sortOrder: Int

    public init(
        id: RequirementID = .init(), jobID: JobID, kind: RequirementKind,
        label: String, isRequired: Bool, sourceText: String? = nil, sortOrder: Int
    ) {
        self.id = id
        self.jobID = jobID
        self.kind = kind
        self.label = label
        self.isRequired = isRequired
        self.sourceText = sourceText
        self.sortOrder = sortOrder
    }
}

public struct JobAnalysis: Codable, Hashable, Sendable, Identifiable {
    public var id: JobAnalysisID
    public var jobID: JobID
    public var profileVersionID: ProfileVersionID
    public var fit: FitScore
    public var requirements: [ApplicationRequirement]
    public var selectedDocumentID: DocumentID?
    public var selectionRationale: String?
    public var model: String
    public var promptVersion: String
    public var schemaVersion: Int
    public var tokenUsage: TokenUsage
    public var createdAt: Date

    public init(
        id: JobAnalysisID = .init(), jobID: JobID, profileVersionID: ProfileVersionID,
        fit: FitScore, requirements: [ApplicationRequirement] = [],
        selectedDocumentID: DocumentID? = nil, selectionRationale: String? = nil,
        model: String, promptVersion: String, schemaVersion: Int,
        tokenUsage: TokenUsage = .init(), createdAt: Date = .now
    ) {
        self.id = id
        self.jobID = jobID
        self.profileVersionID = profileVersionID
        self.fit = fit
        self.requirements = requirements
        self.selectedDocumentID = selectedDocumentID
        self.selectionRationale = selectionRationale
        self.model = model
        self.promptVersion = promptVersion
        self.schemaVersion = schemaVersion
        self.tokenUsage = tokenUsage
        self.createdAt = createdAt
    }
}
