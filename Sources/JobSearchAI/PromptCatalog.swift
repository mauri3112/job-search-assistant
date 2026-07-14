import Foundation

public enum PromptKind: String, CaseIterable, Sendable {
    case profileAnalysis = "profile-analysis-v1"
    case profilePatch = "profile-patch-v1"
    case searchPlan = "search-plan-v1"
    case jobAnalysis = "job-analysis-v1"
    case fitScoring = "fit-scoring-v1"
    case applicationRequirements = "application-requirements-v1"
    case cvSelection = "cv-selection-v1"
    case coverLetter = "cover-letter-v1"
    case motivationLetter = "motivation-letter-v1"
}

public struct PromptTemplate: Sendable, Equatable {
    public var kind: PromptKind
    public var version: String
    public var protectedInstructions: String

    public init(kind: PromptKind, version: String, protectedInstructions: String) {
        self.kind = kind
        self.version = version
        self.protectedInstructions = protectedInstructions
    }
}

public struct PromptCatalog: Sendable {
    public init() {}

    public func load(_ kind: PromptKind) throws -> PromptTemplate {
        guard
            let url = Bundle.module.url(forResource: kind.rawValue, withExtension: "md", subdirectory: "Prompts")
                ?? Bundle.module.url(forResource: kind.rawValue, withExtension: "md")
        else {
            throw LLMProviderError.invalidRequest("Prompt resource is missing: \(kind.rawValue).")
        }
        let text = try String(contentsOf: url, encoding: .utf8)
        return PromptTemplate(kind: kind, version: "1", protectedInstructions: text)
    }
}

public struct ModelCapabilities: Codable, Sendable, Equatable {
    public var structuredOutput: Bool
    public var webSearch: Bool
    public var testedAt: Date?

    public init(structuredOutput: Bool, webSearch: Bool, testedAt: Date? = nil) {
        self.structuredOutput = structuredOutput
        self.webSearch = webSearch
        self.testedAt = testedAt
    }
}

public struct ModelCapabilityManifest: Sendable {
    public static let current = ModelCapabilityManifest()

    public init() {}

    public func knownCapabilities(for modelID: String) -> ModelCapabilities? {
        if modelID.hasPrefix("gpt-5.6") || modelID.hasPrefix("gpt-5.5") || modelID.hasPrefix("gpt-5.4") {
            return ModelCapabilities(structuredOutput: true, webSearch: true)
        }
        return nil
    }
}
