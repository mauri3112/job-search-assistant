import Foundation

public struct ConnectionTestResult: Sendable, Equatable {
    public var model: String
    public var availableModels: Int
    public var capabilities: ModelCapabilities
    public var usage: LLMUsage

    public init(model: String, availableModels: Int, capabilities: ModelCapabilities, usage: LLMUsage) {
        self.model = model
        self.availableModels = availableModels
        self.capabilities = capabilities
        self.usage = usage
    }
}

public actor OpenAIConnectionTester {
    private struct Probe: Codable, Sendable { var ok: Bool }
    private let provider: any LLMProvider
    private let structuredOutput: StructuredOutputService

    public init(provider: any LLMProvider) {
        self.provider = provider
        self.structuredOutput = StructuredOutputService(provider: provider)
    }

    public func test(model: String, includeWebSearchProbe: Bool = false) async throws -> ConnectionTestResult {
        let models = try await provider.listModels()
        guard models.contains(where: { $0.id == model }) else { throw LLMProviderError.unsupportedModel(model) }
        let schema = JSONSchema(
            name: "connection_probe",
            schema: .object([
                "type": .string("object"),
                "properties": .object(["ok": .object(["type": .string("boolean")])]),
                "required": .array([.string("ok")]),
                "additionalProperties": .bool(false),
            ])
        )
        let probe: StructuredLLMResult<Probe> = try await structuredOutput.generate(
            Probe.self,
            request: LLMRequest(
                model: model,
                protectedInstructions: "Return {\"ok\":true} using the required schema.",
                userInput: "Connection test. Do not perform any unrelated work.",
                schema: schema,
                webSearch: includeWebSearchProbe ? WebSearchConfiguration(allowedDomains: ["openai.com"]) : nil,
                maxOutputTokens: 64,
                metadata: ["operation": "connection_test"]
            )
        )
        guard probe.value.ok else { throw LLMProviderError.invalidRequest("The model failed the capability probe.") }
        return ConnectionTestResult(
            model: probe.response.model,
            availableModels: models.count,
            capabilities: ModelCapabilities(
                structuredOutput: true,
                webSearch: includeWebSearchProbe,
                testedAt: Date()
            ),
            usage: probe.response.usage
        )
    }
}

