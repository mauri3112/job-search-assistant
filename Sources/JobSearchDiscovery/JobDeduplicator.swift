import CryptoKit
import Foundation

public struct JobIdentity: Codable, Sendable, Equatable, Hashable {
    public var canonicalURL: URL
    public var externalJobID: String?
    public var sourceName: String?
    public var title: String?
    public var company: String?
    public var location: String?

    public init(
        canonicalURL: URL,
        externalJobID: String? = nil,
        sourceName: String? = nil,
        title: String? = nil,
        company: String? = nil,
        location: String? = nil
    ) {
        self.canonicalURL = canonicalURL
        self.externalJobID = externalJobID
        self.sourceName = sourceName
        self.title = title
        self.company = company
        self.location = location
    }
}

public struct JobDeduplicator: Sendable {
    private let canonicalizer = URLCanonicalizer()
    public init() {}

    public func matches(_ lhs: JobIdentity, _ rhs: JobIdentity) -> Bool {
        if canonicalizer.canonicalize(lhs.canonicalURL) == canonicalizer.canonicalize(rhs.canonicalURL) { return true }
        if let leftID = normalized(lhs.externalJobID), let rightID = normalized(rhs.externalJobID), leftID == rightID,
            normalized(lhs.sourceName) == normalized(rhs.sourceName)
        {
            return true
        }
        return fingerprint(lhs) == fingerprint(rhs)
    }

    public func fingerprint(_ job: JobIdentity) -> String {
        let value = [job.company, job.title, job.location].map { normalized($0) ?? "" }.joined(separator: "|")
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }
}
