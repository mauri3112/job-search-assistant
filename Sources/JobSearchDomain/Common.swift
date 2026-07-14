import Foundation

public enum DomainError: Error, Equatable, Sendable, LocalizedError {
    case invalidValue(field: String, reason: String)
    case notFound(entity: String, id: String)
    case staleVersion(expected: ProfileVersionID, actual: ProfileVersionID)
    case confirmedValueConflict(field: String)
    case invalidPatchOperation(PatchOperationID)
    case invalidState(String)

    public var errorDescription: String? {
        switch self {
        case let .invalidValue(field, reason): "Invalid \(field): \(reason)"
        case let .notFound(entity, id): "\(entity) \(id) was not found."
        case let .staleVersion(expected, actual):
            "The proposal targets profile \(expected), but the current profile is \(actual)."
        case let .confirmedValueConflict(field):
            "The patch would replace the confirmed value for \(field)."
        case let .invalidPatchOperation(id): "Patch operation \(id) is not part of the proposal."
        case let .invalidState(message): message
        }
    }
}

public struct TokenUsage: Codable, Hashable, Sendable {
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
        totalTokens: Int? = nil
    ) {
        self.inputTokens = max(0, inputTokens)
        self.cachedInputTokens = max(0, cachedInputTokens)
        self.outputTokens = max(0, outputTokens)
        self.reasoningTokens = max(0, reasoningTokens)
        self.totalTokens = max(0, totalTokens ?? (inputTokens + outputTokens))
    }
}

/// A Codable value used for profile fields whose schema can evolve without losing typed snapshots.
public indirect enum ProfileValue: Codable, Hashable, Sendable {
    case string(String)
    case number(Double)
    case boolean(Bool)
    case strings([String])
    case object([String: ProfileValue])
    case array([ProfileValue])
    case null

    private enum CodingKeys: String, CodingKey { case type, string, number, boolean, strings, object, array }
    private enum Kind: String, Codable { case string, number, boolean, strings, object, array, null }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .type) {
        case .string: self = .string(try container.decode(String.self, forKey: .string))
        case .number: self = .number(try container.decode(Double.self, forKey: .number))
        case .boolean: self = .boolean(try container.decode(Bool.self, forKey: .boolean))
        case .strings: self = .strings(try container.decode([String].self, forKey: .strings))
        case .object: self = .object(try container.decode([String: ProfileValue].self, forKey: .object))
        case .array: self = .array(try container.decode([ProfileValue].self, forKey: .array))
        case .null: self = .null
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .string(value):
            try container.encode(Kind.string, forKey: .type)
            try container.encode(value, forKey: .string)
        case let .number(value):
            try container.encode(Kind.number, forKey: .type)
            try container.encode(value, forKey: .number)
        case let .boolean(value):
            try container.encode(Kind.boolean, forKey: .type)
            try container.encode(value, forKey: .boolean)
        case let .strings(value):
            try container.encode(Kind.strings, forKey: .type)
            try container.encode(value, forKey: .strings)
        case let .object(value):
            try container.encode(Kind.object, forKey: .type)
            try container.encode(value, forKey: .object)
        case let .array(value):
            try container.encode(Kind.array, forKey: .type)
            try container.encode(value, forKey: .array)
        case .null:
            try container.encode(Kind.null, forKey: .type)
        }
    }
}
