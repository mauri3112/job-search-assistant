import Foundation
import JobSearchAI

public struct OpenAIWebJobDiscoveryProvider: JobDiscoveryProvider, Sendable {
    public let name = "OpenAI web search"
    private let structuredOutput: StructuredOutputService
    private let model: String
    private let promptCatalog: PromptCatalog

    public init(
        structuredOutput: StructuredOutputService, model: String, promptCatalog: PromptCatalog = PromptCatalog()
    ) {
        self.structuredOutput = structuredOutput
        self.model = model
        self.promptCatalog = promptCatalog
    }

    public func discover(using plan: SearchPlan) async throws -> [DiscoveryCandidate] {
        let prompt = try promptCatalog.load(.searchPlan)
        let input = """
            Search queries: \(plan.queries.joined(separator: " | "))
            Target titles: \(plan.targetTitles.joined(separator: ", "))
            Locations: \(plan.locations.joined(separator: ", "))
            Exclusions: \(plan.excludedTerms.joined(separator: ", "))
            Return at most \(plan.maximumResults) public job candidates. Discovery snippets are non-authoritative.
            """
        let result: StructuredLLMResult<CandidateEnvelope> = try await structuredOutput.generate(
            CandidateEnvelope.self,
            request: LLMRequest(
                model: model,
                protectedInstructions: prompt.protectedInstructions,
                userInput: input,
                schema: Self.schema,
                webSearch: WebSearchConfiguration(searchContextSize: "low"),
                metadata: ["operation": "job_discovery", "prompt_version": prompt.version]
            )
        )
        let canonicalizer = URLCanonicalizer()
        let sourceURLs = Set(result.response.sources.map(\.url))
        return result.value.candidates.prefix(plan.maximumResults).compactMap { candidate in
            guard let url = URL(string: candidate.url), let canonical = canonicalizer.canonicalize(url),
                canonical.scheme == "https"
            else { return nil }
            return DiscoveryCandidate(
                url: canonical,
                probableTitle: candidate.title,
                probableCompany: candidate.company,
                probableLocation: candidate.location,
                query: candidate.query,
                source: sourceURLs.contains(url) ? "OpenAI web search" : candidate.source,
                snippet: candidate.snippet
            )
        }
    }

    private struct CandidateEnvelope: Codable, Sendable {
        struct Candidate: Codable, Sendable {
            var url: String
            var title: String?
            var company: String?
            var location: String?
            var query: String?
            var source: String
            var snippet: String?
        }
        var candidates: [Candidate]
    }

    private static let nullableString: JSONValue = .object(["type": .array([.string("string"), .string("null")])])
    private static let schema = JSONSchema(
        name: "job_discovery_candidates",
        schema: .object([
            "type": .string("object"),
            "properties": .object([
                "candidates": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "url": .object(["type": .string("string")]),
                            "title": nullableString,
                            "company": nullableString,
                            "location": nullableString,
                            "query": nullableString,
                            "source": .object(["type": .string("string")]),
                            "snippet": nullableString,
                        ]),
                        "required": .array(
                            ["url", "title", "company", "location", "query", "source", "snippet"].map(JSONValue.string)),
                        "additionalProperties": .bool(false),
                    ]),
                ])
            ]),
            "required": .array([.string("candidates")]),
            "additionalProperties": .bool(false),
        ])
    )
}
