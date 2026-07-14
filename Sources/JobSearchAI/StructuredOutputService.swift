import Foundation

public struct StructuredLLMResult<Value: Sendable>: Sendable {
    public var value: Value
    public var response: LLMResponse
    public var repaired: Bool

    public init(value: Value, response: LLMResponse, repaired: Bool) {
        self.value = value
        self.response = response
        self.repaired = repaired
    }
}

public actor StructuredOutputService {
    private let provider: any LLMProvider
    private let decoder: JSONDecoder

    public init(provider: any LLMProvider, decoder: JSONDecoder = JSONDecoder()) {
        self.provider = provider
        self.decoder = decoder
    }

    public func generate<Value: Decodable & Sendable>(
        _ type: Value.Type,
        request: LLMRequest
    ) async throws -> StructuredLLMResult<Value> {
        precondition(request.schema != nil, "Structured output requires a JSON schema")
        do {
            let response = try await provider.respond(to: request)
            return try decode(type, from: response, repaired: false)
        } catch LLMProviderError.malformedStructuredOutput {
            return try await repair(type, request: request, failure: "The first response was not valid JSON.")
        } catch let error as DecodingError {
            return try await repair(type, request: request, failure: Self.conciseDescription(of: error))
        }
    }

    private func repair<Value: Decodable & Sendable>(
        _ type: Value.Type,
        request: LLMRequest,
        failure: String
    ) async throws -> StructuredLLMResult<Value> {
        var repairRequest = request
        repairRequest.userInput += """

            REPAIR REQUEST:
            The previous answer could not be accepted: \(failure)
            Return a new answer that strictly matches the unchanged JSON schema. Do not add commentary.
            """
        let response = try await provider.respond(to: repairRequest)
        do {
            return try decode(type, from: response, repaired: true)
        } catch {
            throw LLMProviderError.malformedStructuredOutput
        }
    }

    private func decode<Value: Decodable & Sendable>(
        _ type: Value.Type,
        from response: LLMResponse,
        repaired: Bool
    ) throws -> StructuredLLMResult<Value> {
        guard let data = response.structuredData else {
            throw LLMProviderError.malformedStructuredOutput
        }
        return StructuredLLMResult(
            value: try decoder.decode(type, from: data),
            response: response,
            repaired: repaired
        )
    }

    private static func conciseDescription(of error: DecodingError) -> String {
        switch error {
        case .keyNotFound(let key, _): "Missing required field \(key.stringValue)."
        case .typeMismatch(_, let context):
            "Type mismatch at \(context.codingPath.map(\.stringValue).joined(separator: "."))."
        case .valueNotFound(_, let context):
            "Missing value at \(context.codingPath.map(\.stringValue).joined(separator: "."))."
        case .dataCorrupted: "The JSON contained an invalid value."
        @unknown default: "The JSON did not match the required schema."
        }
    }
}

public actor TokenBudgetGate {
    private let maximumTokens: Int
    private var consumedTokens: Int

    public init(maximumTokens: Int, consumedTokens: Int = 0) {
        self.maximumTokens = max(0, maximumTokens)
        self.consumedTokens = max(0, consumedTokens)
    }

    public func admit(estimatedTokens: Int) -> Bool {
        consumedTokens + max(0, estimatedTokens) <= maximumTokens
    }

    public func record(_ usage: LLMUsage) {
        consumedTokens += usage.totalTokens
    }

    public func snapshot() -> (consumed: Int, maximum: Int) {
        (consumedTokens, maximumTokens)
    }
}
