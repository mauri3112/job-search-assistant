import Foundation

public enum JSONValue: Codable, Sendable, Equatable {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case number(Double)
    case bool(Bool)
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .object(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .null: try container.encodeNil()
        }
    }
}

public struct JSONSchema: Codable, Sendable, Equatable {
    public var name: String
    public var description: String?
    public var schema: JSONValue

    public init(name: String, description: String? = nil, schema: JSONValue) {
        self.name = name
        self.description = description
        self.schema = schema
    }
}

public struct WebSearchConfiguration: Codable, Sendable, Equatable {
    public struct ApproximateLocation: Codable, Sendable, Equatable {
        public var country: String?
        public var city: String?
        public var region: String?

        public init(country: String? = nil, city: String? = nil, region: String? = nil) {
            self.country = country
            self.city = city
            self.region = region
        }
    }

    public var allowedDomains: [String]
    public var blockedDomains: [String]
    public var location: ApproximateLocation?
    public var searchContextSize: String?

    public init(
        allowedDomains: [String] = [],
        blockedDomains: [String] = [],
        location: ApproximateLocation? = nil,
        searchContextSize: String? = "low"
    ) {
        self.allowedDomains = allowedDomains
        self.blockedDomains = blockedDomains
        self.location = location
        self.searchContextSize = searchContextSize
    }
}

public struct LLMRequest: Sendable, Equatable {
    public var model: String
    public var protectedInstructions: String
    public var userInput: String
    public var schema: JSONSchema?
    public var webSearch: WebSearchConfiguration?
    public var maxOutputTokens: Int?
    public var metadata: [String: String]

    public init(
        model: String,
        protectedInstructions: String,
        userInput: String,
        schema: JSONSchema? = nil,
        webSearch: WebSearchConfiguration? = nil,
        maxOutputTokens: Int? = nil,
        metadata: [String: String] = [:]
    ) {
        self.model = model
        self.protectedInstructions = protectedInstructions
        self.userInput = userInput
        self.schema = schema
        self.webSearch = webSearch
        self.maxOutputTokens = maxOutputTokens
        self.metadata = metadata
    }
}

public struct LLMUsage: Codable, Sendable, Equatable {
    public var inputTokens: Int
    public var cachedInputTokens: Int
    public var outputTokens: Int
    public var reasoningTokens: Int
    public var totalTokens: Int

    public init(
        inputTokens: Int = 0,
        cachedInputTokens: Int = 0,
        outputTokens: Int = 0,
        reasoningTokens: Int = 0,
        totalTokens: Int = 0
    ) {
        self.inputTokens = inputTokens
        self.cachedInputTokens = cachedInputTokens
        self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens
        self.totalTokens = totalTokens
    }
}

public struct WebSource: Codable, Sendable, Equatable, Hashable {
    public var url: URL
    public var title: String?

    public init(url: URL, title: String? = nil) {
        self.url = url
        self.title = title
    }
}

public struct LLMResponse: Sendable, Equatable {
    public var responseID: String
    public var model: String
    public var text: String
    public var structuredData: Data?
    public var sources: [WebSource]
    public var usage: LLMUsage

    public init(
        responseID: String,
        model: String,
        text: String,
        structuredData: Data?,
        sources: [WebSource],
        usage: LLMUsage
    ) {
        self.responseID = responseID
        self.model = model
        self.text = text
        self.structuredData = structuredData
        self.sources = sources
        self.usage = usage
    }
}

public struct LLMModel: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var ownedBy: String?

    public init(id: String, ownedBy: String? = nil) {
        self.id = id
        self.ownedBy = ownedBy
    }
}

public protocol LLMProvider: Sendable {
    func listModels() async throws -> [LLMModel]
    func respond(to request: LLMRequest) async throws -> LLMResponse
}

public enum LLMProviderError: Error, Sendable, Equatable, LocalizedError {
    case missingCredential
    case invalidCredential
    case quotaExceeded
    case rateLimited(retryAfterSeconds: Double?)
    case unsupportedModel(String)
    case invalidRequest(String)
    case refusal(String)
    case incomplete(String?)
    case malformedStructuredOutput
    case transport(String)
    case server(status: Int, code: String?)

    public var errorDescription: String? {
        switch self {
        case .missingCredential: "An OpenAI API key is required."
        case .invalidCredential: "The OpenAI API key was rejected."
        case .quotaExceeded: "The OpenAI project has no available API quota."
        case .rateLimited: "OpenAI rate-limited the request."
        case .unsupportedModel(let model): "The selected model is unavailable or unsupported: \(model)."
        case .invalidRequest(let message): message
        case .refusal(let message): message
        case .incomplete(let reason): reason ?? "The model response was incomplete."
        case .malformedStructuredOutput: "The model returned data that did not match the required structure."
        case .transport(let message): message
        case .server(let status, _): "OpenAI returned server status \(status)."
        }
    }
}

