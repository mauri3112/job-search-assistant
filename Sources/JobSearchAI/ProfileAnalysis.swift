import Foundation

public struct ProfileDocumentPageInput: Codable, Sendable, Equatable {
    public var documentID: String
    public var displayName: String
    public var pageNumber: Int
    public var text: String

    public init(documentID: String, displayName: String, pageNumber: Int, text: String) {
        self.documentID = documentID
        self.displayName = displayName
        self.pageNumber = pageNumber
        self.text = text
    }
}

public enum ProposedProfileValueKind: String, Codable, Sendable {
    case extractedFact = "extracted_fact"
    case inference
}

public struct ProposedProfileEvidence: Codable, Sendable, Equatable {
    public var documentID: String
    public var pageNumber: Int?
    public var snippet: String
}

public struct ProposedProfileValue: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var fieldPath: String
    public var value: JSONValue
    public var kind: ProposedProfileValueKind
    public var confidence: Double
    public var evidence: [ProposedProfileEvidence]

    public init(
        id: UUID = UUID(),
        fieldPath: String,
        value: JSONValue,
        kind: ProposedProfileValueKind,
        confidence: Double,
        evidence: [ProposedProfileEvidence]
    ) {
        self.id = id
        self.fieldPath = fieldPath
        self.value = value
        self.kind = kind
        self.confidence = min(max(confidence, 0), 1)
        self.evidence = evidence
    }
}

public struct ProfileAnalysisProposal: Codable, Sendable, Equatable {
    public var summary: String
    public var values: [ProposedProfileValue]
    public var openQuestions: [String]
    public var model: String
    public var promptVersion: String
    public var usage: LLMUsage

    public init(
        summary: String,
        values: [ProposedProfileValue],
        openQuestions: [String],
        model: String,
        promptVersion: String,
        usage: LLMUsage
    ) {
        self.summary = summary
        self.values = values
        self.openQuestions = openQuestions
        self.model = model
        self.promptVersion = promptVersion
        self.usage = usage
    }
}

public protocol ProfileAnalyzer: Sendable {
    func analyze(pages: [ProfileDocumentPageInput], model: String) async throws -> ProfileAnalysisProposal
}

public struct OpenAIProfileAnalyzer: ProfileAnalyzer, Sendable {
    private let structuredOutput: StructuredOutputService
    private let promptCatalog: PromptCatalog

    public init(structuredOutput: StructuredOutputService, promptCatalog: PromptCatalog = PromptCatalog()) {
        self.structuredOutput = structuredOutput
        self.promptCatalog = promptCatalog
    }

    public func analyze(pages: [ProfileDocumentPageInput], model: String) async throws -> ProfileAnalysisProposal {
        guard !pages.isEmpty else {
            throw LLMProviderError.invalidRequest("At least one extracted CV page is required.")
        }
        let prompt = try promptCatalog.load(.profileAnalysis)
        let compactPages = pages.prefix(500).map { page in
            """
            <document id="\(page.documentID)" name="\(page.displayName)" page="\(page.pageNumber)">
            \(page.text.prefix(30_000))
            </document>
            """
        }.joined(separator: "\n")
        let result: StructuredLLMResult<WireProposal> = try await structuredOutput.generate(
            WireProposal.self,
            request: LLMRequest(
                model: model,
                protectedInstructions: prompt.protectedInstructions,
                userInput: compactPages,
                schema: Self.schema,
                metadata: ["operation": "profile_analysis", "prompt_version": prompt.version]
            )
        )
        return ProfileAnalysisProposal(
            summary: result.value.summary,
            values: result.value.values.map(\.domainValue),
            openQuestions: result.value.openQuestions,
            model: result.response.model,
            promptVersion: prompt.version,
            usage: result.response.usage
        )
    }
}

public enum ProfilePatchOperationKind: String, Codable, Sendable { case add, replace, remove, reorder }

public struct ProfilePatchOperation: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var operation: ProfilePatchOperationKind
    public var fieldPath: String
    public var value: JSONValue?
    public var rationale: String

    public init(
        id: UUID = UUID(),
        operation: ProfilePatchOperationKind,
        fieldPath: String,
        value: JSONValue?,
        rationale: String
    ) {
        self.id = id
        self.operation = operation
        self.fieldPath = fieldPath
        self.value = value
        self.rationale = rationale
    }
}

public struct ProfileChatResult: Codable, Sendable, Equatable {
    public var message: String
    public var baseProfileVersion: String
    public var operations: [ProfilePatchOperation]
    public var model: String
    public var promptVersion: String
    public var usage: LLMUsage
}

public protocol ProfileChatProvider: Sendable {
    func respond(
        message: String,
        profileJSON: String,
        profileVersion: String,
        conversation: [String],
        model: String
    ) async throws -> ProfileChatResult
}

public struct OpenAIProfileChatProvider: ProfileChatProvider, Sendable {
    private let structuredOutput: StructuredOutputService
    private let promptCatalog: PromptCatalog

    public init(structuredOutput: StructuredOutputService, promptCatalog: PromptCatalog = PromptCatalog()) {
        self.structuredOutput = structuredOutput
        self.promptCatalog = promptCatalog
    }

    public func respond(
        message: String,
        profileJSON: String,
        profileVersion: String,
        conversation: [String],
        model: String
    ) async throws -> ProfileChatResult {
        let prompt = try promptCatalog.load(.profilePatch)
        let input = """
            BASE PROFILE VERSION: \(profileVersion)
            CURRENT STRUCTURED PROFILE:
            \(profileJSON)

            RECENT CONVERSATION:
            \(conversation.suffix(20).joined(separator: "\n"))

            USER MESSAGE:
            \(message)
            """
        let result: StructuredLLMResult<WireChat> = try await structuredOutput.generate(
            WireChat.self,
            request: LLMRequest(
                model: model,
                protectedInstructions: prompt.protectedInstructions,
                userInput: input,
                schema: Self.schema,
                metadata: ["operation": "profile_chat", "prompt_version": prompt.version]
            )
        )
        return ProfileChatResult(
            message: result.value.message,
            baseProfileVersion: profileVersion,
            operations: result.value.operations.map(\.domainValue),
            model: result.response.model,
            promptVersion: prompt.version,
            usage: result.response.usage
        )
    }
}

private struct WireProposal: Codable, Sendable {
    struct Value: Codable, Sendable {
        struct Evidence: Codable, Sendable {
            var documentID: String
            var pageNumber: Int?
            var snippet: String
        }
        var fieldPath: String
        var valueJSON: String
        var kind: ProposedProfileValueKind
        var confidence: Double
        var evidence: [Evidence]

        var domainValue: ProposedProfileValue {
            ProposedProfileValue(
                fieldPath: fieldPath, value: Self.decodeValue(valueJSON), kind: kind, confidence: confidence,
                evidence: evidence.map {
                    ProposedProfileEvidence(documentID: $0.documentID, pageNumber: $0.pageNumber, snippet: $0.snippet)
                }
            )
        }

        private static func decodeValue(_ string: String) -> JSONValue {
            guard let data = string.data(using: .utf8),
                let value = try? JSONDecoder().decode(JSONValue.self, from: data)
            else {
                return .string(string)
            }
            return value
        }
    }
    var summary: String
    var values: [Value]
    var openQuestions: [String]
}

private struct WireChat: Codable, Sendable {
    struct Operation: Codable, Sendable {
        var operation: ProfilePatchOperationKind
        var fieldPath: String
        var valueJSON: String?
        var rationale: String
        var domainValue: ProfilePatchOperation {
            ProfilePatchOperation(
                operation: operation,
                fieldPath: fieldPath,
                value: valueJSON.flatMap(Self.decodeValue),
                rationale: rationale
            )
        }

        private static func decodeValue(_ string: String) -> JSONValue {
            guard let data = string.data(using: .utf8),
                let value = try? JSONDecoder().decode(JSONValue.self, from: data)
            else {
                return .string(string)
            }
            return value
        }
    }
    var message: String
    var operations: [Operation]
}

private enum ProfileSchemas {
    static let nullableInteger: JSONValue = .object(["type": .array([.string("integer"), .string("null")])])
    static let nullableString: JSONValue = .object(["type": .array([.string("string"), .string("null")])])
}

extension OpenAIProfileAnalyzer {
    fileprivate static let schema = JSONSchema(
        name: "profile_analysis",
        schema: .object([
            "type": .string("object"),
            "properties": .object([
                "summary": .object(["type": .string("string")]),
                "values": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "fieldPath": .object(["type": .string("string")]),
                            "valueJSON": .object([
                                "type": .string("string"),
                                "description": .string("The field value serialized as compact JSON."),
                            ]),
                            "kind": .object([
                                "type": .string("string"),
                                "enum": .array([.string("extracted_fact"), .string("inference")]),
                            ]),
                            "confidence": .object([
                                "type": .string("number"), "minimum": .number(0), "maximum": .number(1),
                            ]),
                            "evidence": .object([
                                "type": .string("array"),
                                "items": .object([
                                    "type": .string("object"),
                                    "properties": .object([
                                        "documentID": .object(["type": .string("string")]),
                                        "pageNumber": ProfileSchemas.nullableInteger,
                                        "snippet": .object(["type": .string("string")]),
                                    ]),
                                    "required": .array(["documentID", "pageNumber", "snippet"].map(JSONValue.string)),
                                    "additionalProperties": .bool(false),
                                ]),
                            ]),
                        ]),
                        "required": .array(
                            ["fieldPath", "valueJSON", "kind", "confidence", "evidence"].map(JSONValue.string)),
                        "additionalProperties": .bool(false),
                    ]),
                ]),
                "openQuestions": .object(["type": .string("array"), "items": .object(["type": .string("string")])]),
            ]),
            "required": .array(["summary", "values", "openQuestions"].map(JSONValue.string)),
            "additionalProperties": .bool(false),
        ])
    )
}

extension OpenAIProfileChatProvider {
    fileprivate static let schema = JSONSchema(
        name: "profile_chat_response",
        schema: .object([
            "type": .string("object"),
            "properties": .object([
                "message": .object(["type": .string("string")]),
                "operations": .object([
                    "type": .string("array"),
                    "items": .object([
                        "type": .string("object"),
                        "properties": .object([
                            "operation": .object([
                                "type": .string("string"),
                                "enum": .array(["add", "replace", "remove", "reorder"].map(JSONValue.string)),
                            ]),
                            "fieldPath": .object(["type": .string("string")]),
                            "valueJSON": ProfileSchemas.nullableString,
                            "rationale": .object(["type": .string("string")]),
                        ]),
                        "required": .array(["operation", "fieldPath", "valueJSON", "rationale"].map(JSONValue.string)),
                        "additionalProperties": .bool(false),
                    ]),
                ]),
            ]),
            "required": .array(["message", "operations"].map(JSONValue.string)),
            "additionalProperties": .bool(false),
        ])
    )
}
