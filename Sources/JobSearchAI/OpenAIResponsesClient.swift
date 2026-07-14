import Foundation

public protocol HTTPTransport: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public struct URLSessionTransport: HTTPTransport, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public static func ephemeral() -> URLSessionTransport {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 90
        configuration.timeoutIntervalForResource = 120
        return URLSessionTransport(session: URLSession(configuration: configuration))
    }

    public func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw LLMProviderError.transport("OpenAI returned a non-HTTP response.")
        }
        return (data, httpResponse)
    }
}

public actor OpenAIResponsesClient: LLMProvider {
    public typealias CredentialProvider = @Sendable () async throws -> String

    private let baseURL: URL
    private let transport: any HTTPTransport
    private let credentialProvider: CredentialProvider
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(
        baseURL: URL = URL(string: "https://api.openai.com/v1")!,
        transport: any HTTPTransport = URLSessionTransport.ephemeral(),
        credentialProvider: @escaping CredentialProvider
    ) {
        self.baseURL = baseURL
        self.transport = transport
        self.credentialProvider = credentialProvider
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
    }

    public func listModels() async throws -> [LLMModel] {
        var request = URLRequest(url: baseURL.appending(path: "models"))
        request.httpMethod = "GET"
        try await authorize(&request)
        let (data, response) = try await transport.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            throw decodeAPIError(data: data, response: response)
        }
        let envelope = try decoder.decode(ModelListEnvelope.self, from: data)
        return envelope.data
            .map { LLMModel(id: $0.id, ownedBy: $0.ownedBy) }
            .sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }

    public func respond(to request: LLMRequest) async throws -> LLMResponse {
        let requestBody = try encoder.encode(makeRequestBody(request))
        var attempt = 0

        while true {
            try Task.checkCancellation()
            var urlRequest = URLRequest(url: baseURL.appending(path: "responses"))
            urlRequest.httpMethod = "POST"
            urlRequest.httpBody = requestBody
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
            try await authorize(&urlRequest)

            do {
                let (data, response) = try await transport.data(for: urlRequest)
                if (200..<300).contains(response.statusCode) {
                    return try decodeResponse(data: data, expectedStructuredOutput: request.schema != nil)
                }

                let error = decodeAPIError(data: data, response: response)
                guard shouldRetry(status: response.statusCode), attempt < 2 else { throw error }
                attempt += 1
                try await backoff(attempt: attempt, response: response)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as LLMProviderError {
                throw error
            } catch {
                guard attempt < 2 else {
                    throw LLMProviderError.transport("The OpenAI request failed: \(error.localizedDescription)")
                }
                attempt += 1
                try await backoff(attempt: attempt, response: nil)
            }
        }
    }

    private func authorize(_ request: inout URLRequest) async throws {
        let apiKey = try await credentialProvider().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw LLMProviderError.missingCredential }
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
    }

    private func makeRequestBody(_ request: LLMRequest) -> ResponseRequestBody {
        let format = request.schema.map {
            ResponseRequestBody.Text.Format(
                type: "json_schema",
                name: $0.name,
                description: $0.description,
                strict: true,
                schema: $0.schema
            )
        }
        let webTool = request.webSearch.map {
            ResponseRequestBody.Tool(
                type: "web_search",
                searchContextSize: $0.searchContextSize,
                filters: ($0.allowedDomains.isEmpty && $0.blockedDomains.isEmpty)
                    ? nil
                    : .init(
                        allowedDomains: Array($0.allowedDomains.prefix(100)),
                        blockedDomains: Array($0.blockedDomains.prefix(100))
                    ),
                userLocation: $0.location.map {
                    .init(type: "approximate", country: $0.country, city: $0.city, region: $0.region)
                }
            )
        }

        return ResponseRequestBody(
            model: request.model,
            instructions: request.protectedInstructions,
            input: [.init(role: "user", content: [.init(type: "input_text", text: request.userInput)])],
            text: format.map { .init(format: $0) },
            tools: webTool.map { [$0] },
            include: webTool == nil ? nil : ["web_search_call.action.sources"],
            maxOutputTokens: request.maxOutputTokens,
            store: false,
            metadata: request.metadata.isEmpty ? nil : request.metadata
        )
    }

    private func decodeResponse(data: Data, expectedStructuredOutput: Bool) throws -> LLMResponse {
        let envelope = try decoder.decode(ResponseEnvelope.self, from: data)
        if envelope.status == "incomplete" {
            throw LLMProviderError.incomplete(envelope.incompleteDetails?.reason)
        }

        var outputText: [String] = []
        var sources = Set<WebSource>()
        for item in envelope.output {
            if let actionSources = item.action?.sources {
                for source in actionSources {
                    if let url = URL(string: source.url), ["http", "https"].contains(url.scheme?.lowercased()) {
                        sources.insert(WebSource(url: url, title: source.title))
                    }
                }
            }
            for content in item.content ?? [] {
                if content.type == "refusal", let refusal = content.refusal {
                    throw LLMProviderError.refusal(refusal)
                }
                if content.type == "output_text", let text = content.text {
                    outputText.append(text)
                }
                for annotation in content.annotations ?? [] {
                    if annotation.type == "url_citation", let value = annotation.url,
                        let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased())
                    {
                        sources.insert(WebSource(url: url, title: annotation.title))
                    }
                }
            }
        }

        let text = outputText.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let structuredData: Data?
        if expectedStructuredOutput {
            guard let candidate = text.data(using: .utf8),
                (try? JSONSerialization.jsonObject(with: candidate)) != nil
            else {
                throw LLMProviderError.malformedStructuredOutput
            }
            structuredData = candidate
        } else {
            structuredData = nil
        }

        let usage =
            envelope.usage.map {
                LLMUsage(
                    inputTokens: $0.inputTokens,
                    cachedInputTokens: $0.inputTokensDetails?.cachedTokens ?? 0,
                    outputTokens: $0.outputTokens,
                    reasoningTokens: $0.outputTokensDetails?.reasoningTokens ?? 0,
                    totalTokens: $0.totalTokens
                )
            } ?? LLMUsage()

        return LLMResponse(
            responseID: envelope.id,
            model: envelope.model,
            text: text,
            structuredData: structuredData,
            sources: sources.sorted { $0.url.absoluteString < $1.url.absoluteString },
            usage: usage
        )
    }

    private func decodeAPIError(data: Data, response: HTTPURLResponse) -> LLMProviderError {
        let envelope = try? decoder.decode(APIErrorEnvelope.self, from: data)
        let code = envelope?.error.code
        let message = envelope?.error.message ?? "The OpenAI request failed."
        switch response.statusCode {
        case 401, 403: return .invalidCredential
        case 429 where code == "insufficient_quota": return .quotaExceeded
        case 429:
            let retryAfter = response.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init)
            return .rateLimited(retryAfterSeconds: retryAfter)
        case 400 where code == "model_not_found": return .unsupportedModel(message)
        case 400..<500: return .invalidRequest(message)
        default: return .server(status: response.statusCode, code: code)
        }
    }

    private func shouldRetry(status: Int) -> Bool {
        status == 408 || status == 409 || status == 429 || (500..<600).contains(status)
    }

    private func backoff(attempt: Int, response: HTTPURLResponse?) async throws {
        if let value = response?.value(forHTTPHeaderField: "Retry-After"), let seconds = Double(value) {
            try await Task.sleep(for: .seconds(min(seconds, 30)))
            return
        }
        let base = min(pow(2.0, Double(attempt - 1)), 8)
        let jitter = Double.random(in: 0...0.35)
        try await Task.sleep(for: .seconds(base + jitter))
    }
}

private struct ResponseRequestBody: Encodable {
    struct Input: Encodable {
        var role: String
        var content: [Content]
    }
    struct Content: Encodable {
        var type: String
        var text: String
    }
    struct Text: Encodable {
        struct Format: Encodable {
            var type: String
            var name: String
            var description: String?
            var strict: Bool
            var schema: JSONValue
        }
        var format: Format
    }
    struct Tool: Encodable {
        struct Filters: Encodable {
            var allowedDomains: [String]
            var blockedDomains: [String]
            enum CodingKeys: String, CodingKey {
                case allowedDomains = "allowed_domains"
                case blockedDomains = "blocked_domains"
            }
        }
        struct UserLocation: Encodable {
            var type: String
            var country: String?
            var city: String?
            var region: String?
        }
        var type: String
        var searchContextSize: String?
        var filters: Filters?
        var userLocation: UserLocation?
        enum CodingKeys: String, CodingKey {
            case type, filters
            case searchContextSize = "search_context_size"
            case userLocation = "user_location"
        }
    }

    var model: String
    var instructions: String
    var input: [Input]
    var text: Text?
    var tools: [Tool]?
    var include: [String]?
    var maxOutputTokens: Int?
    var store: Bool
    var metadata: [String: String]?

    enum CodingKeys: String, CodingKey {
        case model, instructions, input, text, tools, include, store, metadata
        case maxOutputTokens = "max_output_tokens"
    }
}

private struct ResponseEnvelope: Decodable {
    struct IncompleteDetails: Decodable { var reason: String? }
    struct Usage: Decodable {
        struct InputDetails: Decodable {
            var cachedTokens: Int
            enum CodingKeys: String, CodingKey { case cachedTokens = "cached_tokens" }
        }
        struct OutputDetails: Decodable {
            var reasoningTokens: Int
            enum CodingKeys: String, CodingKey { case reasoningTokens = "reasoning_tokens" }
        }
        var inputTokens: Int
        var inputTokensDetails: InputDetails?
        var outputTokens: Int
        var outputTokensDetails: OutputDetails?
        var totalTokens: Int
        enum CodingKeys: String, CodingKey {
            case inputTokens = "input_tokens"
            case inputTokensDetails = "input_tokens_details"
            case outputTokens = "output_tokens"
            case outputTokensDetails = "output_tokens_details"
            case totalTokens = "total_tokens"
        }
    }
    struct OutputItem: Decodable {
        struct Content: Decodable {
            struct Annotation: Decodable {
                var type: String
                var url: String?
                var title: String?
            }
            var type: String
            var text: String?
            var refusal: String?
            var annotations: [Annotation]?
        }
        struct Action: Decodable {
            struct Source: Decodable {
                var url: String
                var title: String?
            }
            var sources: [Source]?
        }
        var type: String
        var content: [Content]?
        var action: Action?
    }

    var id: String
    var model: String
    var status: String?
    var incompleteDetails: IncompleteDetails?
    var output: [OutputItem]
    var usage: Usage?

    enum CodingKeys: String, CodingKey {
        case id, model, status, output, usage
        case incompleteDetails = "incomplete_details"
    }
}

private struct ModelListEnvelope: Decodable {
    struct Model: Decodable {
        var id: String
        var ownedBy: String?
        enum CodingKeys: String, CodingKey {
            case id
            case ownedBy = "owned_by"
        }
    }
    var data: [Model]
}

private struct APIErrorEnvelope: Decodable {
    struct APIError: Decodable {
        var message: String
        var code: String?
    }
    var error: APIError
}
