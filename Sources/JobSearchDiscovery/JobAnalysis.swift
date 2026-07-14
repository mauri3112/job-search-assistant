import Foundation
import JobSearchAI

public enum FitDimensionKind: String, Codable, Sendable, CaseIterable {
    case roleTasks = "role_tasks"
    case requiredSkills = "required_skills"
    case preferredSkills = "preferred_skills"
    case experienceSeniority = "experience_seniority"
    case domain = "domain"
    case education = "education"
    case language = "language"
    case locationRemote = "location_remote"
    case employmentConditions = "employment_conditions"
    case candidatePreferences = "candidate_preferences"

    public var weight: Double {
        switch self {
        case .roleTasks, .requiredSkills: 20
        case .experienceSeniority: 15
        case .preferredSkills, .domain: 10
        case .language, .locationRemote: 7
        case .education: 5
        case .employmentConditions, .candidatePreferences: 3
        }
    }
}

public enum FitDimensionStatus: String, Codable, Sendable { case match, partial, mismatch, unknown }

public struct FitDimensionAssessment: Codable, Sendable, Equatable {
    public var dimension: FitDimensionKind
    public var status: FitDimensionStatus
    public var score: Double?
    public var positiveEvidence: [String]
    public var missingEvidence: [String]
    public var uncertainties: [String]

    public init(
        dimension: FitDimensionKind,
        status: FitDimensionStatus,
        score: Double?,
        positiveEvidence: [String] = [],
        missingEvidence: [String] = [],
        uncertainties: [String] = []
    ) {
        self.dimension = dimension
        self.status = status
        self.score = score
        self.positiveEvidence = positiveEvidence
        self.missingEvidence = missingEvidence
        self.uncertainties = uncertainties
    }
}

public struct FitScore: Codable, Sendable, Equatable {
    public var overall: Double
    public var knownEvidenceCoverage: Double
    public var dimensions: [FitDimensionAssessment]
    public var dealBreakers: [String]
    public var explanation: String
}

public enum RequirementNecessity: String, Codable, Sendable { case required, optional, unclear }

public struct AnalyzedApplicationRequirement: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var documentType: String
    public var necessity: RequirementNecessity
    public var language: String?
    public var fileFormat: String?
    public var filename: String?
    public var order: Int?
    public var mustBeSigned: Bool?
    public var mustBeMerged: Bool?
    public var evidence: String?
    public var confidence: Double

    public init(
        id: UUID = UUID(),
        documentType: String,
        necessity: RequirementNecessity,
        language: String? = nil,
        fileFormat: String? = nil,
        filename: String? = nil,
        order: Int? = nil,
        mustBeSigned: Bool? = nil,
        mustBeMerged: Bool? = nil,
        evidence: String? = nil,
        confidence: Double
    ) {
        self.id = id
        self.documentType = documentType
        self.necessity = necessity
        self.language = language
        self.fileFormat = fileFormat
        self.filename = filename
        self.order = order
        self.mustBeSigned = mustBeSigned
        self.mustBeMerged = mustBeMerged
        self.evidence = evidence
        self.confidence = min(max(confidence, 0), 1)
    }
}

public struct JobAnalysisResult: Codable, Sendable, Equatable {
    public var fit: FitScore
    public var requiredQualifications: [String]
    public var preferredQualifications: [String]
    public var candidateStrengths: [String]
    public var missingQualifications: [String]
    public var uncertainties: [String]
    public var requirements: [AnalyzedApplicationRequirement]
    public var applicationLanguage: String?
    public var recommendedCVID: String?
    public var recommendedCVRationale: String?
    public var coverLetterRequired: Bool?
    public var motivationLetterRequired: Bool?
    public var model: String
    public var promptVersion: String
    public var usage: LLMUsage
}

public struct CVAnalysisOption: Codable, Sendable, Equatable {
    public var id: String
    public var name: String
    public var language: String?
    public var tags: [String]
    public var summary: String

    public init(id: String, name: String, language: String? = nil, tags: [String] = [], summary: String) {
        self.id = id
        self.name = name
        self.language = language
        self.tags = tags
        self.summary = summary
    }
}

public struct OpenAIJobAnalyzer: JobAnalyzer, Sendable {
    public typealias Analysis = JobAnalysisResult

    private let structuredOutput: StructuredOutputService
    private let model: String
    private let confirmedProfile: String
    private let cvOptions: [CVAnalysisOption]
    private let promptCatalog: PromptCatalog

    public init(
        structuredOutput: StructuredOutputService,
        model: String,
        confirmedProfile: String,
        cvOptions: [CVAnalysisOption],
        promptCatalog: PromptCatalog = PromptCatalog()
    ) {
        self.structuredOutput = structuredOutput
        self.model = model
        self.confirmedProfile = confirmedProfile
        self.cvOptions = cvOptions
        self.promptCatalog = promptCatalog
    }

    public func analyze(_ job: ExtractedJob) async throws -> JobAnalysisResult {
        let prompt = try promptCatalog.load(.jobAnalysis)
        let cvJSON = String(data: try JSONEncoder().encode(cvOptions), encoding: .utf8) ?? "[]"
        let input = """
            CONFIRMED PROFILE:
            \(confirmedProfile)

            AVAILABLE CV VARIANTS:
            \(cvJSON)

            JOB:
            URL: \(job.canonicalURL.absoluteString)
            Title: \(job.title ?? "Unknown")
            Company: \(job.company ?? "Unknown")
            Location: \(job.location ?? "Unknown")
            Description:
            \(job.descriptionText)
            """
        let result: StructuredLLMResult<WireAnalysis> = try await structuredOutput.generate(
            WireAnalysis.self,
            request: LLMRequest(
                model: model,
                protectedInstructions: prompt.protectedInstructions,
                userInput: input,
                schema: Self.schema,
                metadata: ["operation": "job_analysis", "prompt_version": prompt.version]
            )
        )
        let dimensions = result.value.fitDimensions.compactMap { $0.domainValue }
        let fit = Self.aggregate(
            dimensions: dimensions,
            dealBreakers: result.value.dealBreakers,
            explanation: result.value.fitExplanation
        )
        let requirements = result.value.requirements.map { $0.domainValue }
        return JobAnalysisResult(
            fit: fit,
            requiredQualifications: result.value.requiredQualifications,
            preferredQualifications: result.value.preferredQualifications,
            candidateStrengths: result.value.candidateStrengths,
            missingQualifications: result.value.missingQualifications,
            uncertainties: result.value.uncertainties,
            requirements: requirements,
            applicationLanguage: result.value.applicationLanguage,
            recommendedCVID: result.value.recommendedCVID,
            recommendedCVRationale: result.value.recommendedCVRationale,
            coverLetterRequired: result.value.coverLetterRequired,
            motivationLetterRequired: result.value.motivationLetterRequired,
            model: result.response.model,
            promptVersion: prompt.version,
            usage: result.response.usage
        )
    }

    public static func aggregate(
        dimensions: [FitDimensionAssessment],
        dealBreakers: [String],
        explanation: String
    ) -> FitScore {
        let known = dimensions.filter { $0.status != .unknown && $0.score != nil }
        let knownWeight = known.reduce(0) { $0 + $1.dimension.weight }
        let weighted = known.reduce(0) { partial, item in
            partial + min(max(item.score ?? 0, 0), 100) * item.dimension.weight
        }
        var overall = knownWeight > 0 ? weighted / knownWeight : 0
        if !dealBreakers.isEmpty { overall = min(overall, 25) }
        return FitScore(
            overall: (overall * 10).rounded() / 10,
            knownEvidenceCoverage: knownWeight,
            dimensions: dimensions,
            dealBreakers: dealBreakers,
            explanation: explanation
        )
    }
}

private struct WireAnalysis: Codable, Sendable {
    struct WireDimension: Codable, Sendable {
        var dimension: String
        var status: String
        var score: Double?
        var positiveEvidence: [String]
        var missingEvidence: [String]
        var uncertainties: [String]

        var domainValue: FitDimensionAssessment? {
            guard let dimension = FitDimensionKind(rawValue: dimension),
                let status = FitDimensionStatus(rawValue: status)
            else { return nil }
            return FitDimensionAssessment(
                dimension: dimension, status: status, score: status == .unknown ? nil : score,
                positiveEvidence: positiveEvidence, missingEvidence: missingEvidence, uncertainties: uncertainties
            )
        }
    }
    struct WireRequirement: Codable, Sendable {
        var documentType: String
        var necessity: String
        var language: String?
        var fileFormat: String?
        var filename: String?
        var order: Int?
        var mustBeSigned: Bool?
        var mustBeMerged: Bool?
        var evidence: String?
        var confidence: Double

        var domainValue: AnalyzedApplicationRequirement {
            AnalyzedApplicationRequirement(
                documentType: documentType,
                necessity: RequirementNecessity(rawValue: necessity) ?? .unclear,
                language: language, fileFormat: fileFormat, filename: filename, order: order,
                mustBeSigned: mustBeSigned, mustBeMerged: mustBeMerged, evidence: evidence, confidence: confidence
            )
        }
    }

    var fitDimensions: [WireDimension]
    var fitExplanation: String
    var dealBreakers: [String]
    var requiredQualifications: [String]
    var preferredQualifications: [String]
    var candidateStrengths: [String]
    var missingQualifications: [String]
    var uncertainties: [String]
    var requirements: [WireRequirement]
    var applicationLanguage: String?
    var recommendedCVID: String?
    var recommendedCVRationale: String?
    var coverLetterRequired: Bool?
    var motivationLetterRequired: Bool?
}

extension OpenAIJobAnalyzer {
    fileprivate static let nullableString: JSONValue = .object(["type": .array([.string("string"), .string("null")])])
    fileprivate static let nullableBool: JSONValue = .object(["type": .array([.string("boolean"), .string("null")])])
    fileprivate static let nullableNumber: JSONValue = .object(["type": .array([.string("number"), .string("null")])])
    fileprivate static let stringArray: JSONValue = .object([
        "type": .string("array"), "items": .object(["type": .string("string")]),
    ])
    fileprivate static let schema = JSONSchema(
        name: "job_analysis",
        schema: .object([
            "type": .string("object"),
            "properties": .object([
                "fitDimensions": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "dimension": .object([
                                "type": .string("string"),
                                "enum": .array(FitDimensionKind.allCases.map { .string($0.rawValue) }),
                            ]),
                            "status": .object([
                                "type": .string("string"),
                                "enum": .array(["match", "partial", "mismatch", "unknown"].map(JSONValue.string)),
                            ]),
                            "score": nullableNumber,
                            "positiveEvidence": stringArray,
                            "missingEvidence": stringArray,
                            "uncertainties": stringArray,
                        ]),
                        "required": .array(
                            ["dimension", "status", "score", "positiveEvidence", "missingEvidence", "uncertainties"]
                                .map(JSONValue.string)),
                        "additionalProperties": .bool(false),
                    ]),
                ]),
                "fitExplanation": .object(["type": .string("string")]),
                "dealBreakers": stringArray,
                "requiredQualifications": stringArray,
                "preferredQualifications": stringArray,
                "candidateStrengths": stringArray,
                "missingQualifications": stringArray,
                "uncertainties": stringArray,
                "requirements": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "documentType": .object(["type": .string("string")]),
                            "necessity": .object([
                                "type": .string("string"),
                                "enum": .array(["required", "optional", "unclear"].map(JSONValue.string)),
                            ]),
                            "language": nullableString, "fileFormat": nullableString, "filename": nullableString,
                            "order": .object(["type": .array([.string("integer"), .string("null")])]),
                            "mustBeSigned": nullableBool, "mustBeMerged": nullableBool, "evidence": nullableString,
                            "confidence": .object([
                                "type": .string("number"), "minimum": .number(0), "maximum": .number(1),
                            ]),
                        ]),
                        "required": .array(
                            [
                                "documentType", "necessity", "language", "fileFormat", "filename", "order",
                                "mustBeSigned", "mustBeMerged", "evidence", "confidence",
                            ].map(JSONValue.string)),
                        "additionalProperties": .bool(false),
                    ]),
                ]),
                "applicationLanguage": nullableString,
                "recommendedCVID": nullableString,
                "recommendedCVRationale": nullableString,
                "coverLetterRequired": nullableBool,
                "motivationLetterRequired": nullableBool,
            ]),
            "required": .array(
                [
                    "fitDimensions", "fitExplanation", "dealBreakers", "requiredQualifications",
                    "preferredQualifications",
                    "candidateStrengths", "missingQualifications", "uncertainties", "requirements",
                    "applicationLanguage",
                    "recommendedCVID", "recommendedCVRationale", "coverLetterRequired", "motivationLetterRequired",
                ].map(JSONValue.string)),
            "additionalProperties": .bool(false),
        ])
    )
}
