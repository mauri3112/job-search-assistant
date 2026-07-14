import Foundation

public struct SearchConfiguration: Codable, Hashable, Sendable, Identifiable {
    public var id: SearchConfigurationID
    public var name: String
    public var query: String
    public var locations: [String]
    public var remoteOnly: Bool
    public var isEnabled: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: SearchConfigurationID = .init(), name: String, query: String,
        locations: [String] = [], remoteOnly: Bool = false, isEnabled: Bool = true,
        createdAt: Date = .now, updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.query = query
        self.locations = locations
        self.remoteOnly = remoteOnly
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public enum SearchSourceKind: String, Codable, Sendable {
    case hostedWebSearch
    case configuredWebsite
}

public struct SearchSource: Codable, Hashable, Sendable, Identifiable {
    public var id: SearchSourceID
    public var configurationID: SearchConfigurationID?
    public var name: String
    public var kind: SearchSourceKind
    public var baseURL: URL?
    public var isEnabled: Bool
    public var createdAt: Date

    public init(
        id: SearchSourceID = .init(), configurationID: SearchConfigurationID? = nil,
        name: String, kind: SearchSourceKind, baseURL: URL? = nil,
        isEnabled: Bool = true, createdAt: Date = .now
    ) {
        self.id = id
        self.configurationID = configurationID
        self.name = name
        self.kind = kind
        self.baseURL = baseURL
        self.isEnabled = isEnabled
        self.createdAt = createdAt
    }
}

public enum SearchRunTrigger: String, Codable, Sendable { case manual, scheduled, catchUp }
public enum SearchRunStatus: String, Codable, Sendable { case queued, running, completed, partial, failed, cancelled }

public struct SearchRun: Codable, Hashable, Sendable, Identifiable {
    public var id: SearchRunID
    public var configurationID: SearchConfigurationID
    public var trigger: SearchRunTrigger
    public var status: SearchRunStatus
    public var startedAt: Date
    public var finishedAt: Date?
    public var discoveredCount: Int
    public var analyzedCount: Int
    public var errorSummary: String?

    public init(
        id: SearchRunID = .init(), configurationID: SearchConfigurationID,
        trigger: SearchRunTrigger, status: SearchRunStatus = .queued,
        startedAt: Date = .now, finishedAt: Date? = nil,
        discoveredCount: Int = 0, analyzedCount: Int = 0, errorSummary: String? = nil
    ) {
        self.id = id
        self.configurationID = configurationID
        self.trigger = trigger
        self.status = status
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.discoveredCount = max(0, discoveredCount)
        self.analyzedCount = max(0, analyzedCount)
        self.errorSummary = errorSummary
    }
}

public struct SearchCandidate: Codable, Hashable, Sendable, Identifiable {
    public var id: SearchCandidateID
    public var runID: SearchRunID
    public var sourceID: SearchSourceID?
    public var url: URL
    public var title: String?
    public var company: String?
    public var provenance: String
    public var discoveredAt: Date

    public init(
        id: SearchCandidateID = .init(), runID: SearchRunID,
        sourceID: SearchSourceID? = nil, url: URL, title: String? = nil,
        company: String? = nil, provenance: String, discoveredAt: Date = .now
    ) {
        self.id = id
        self.runID = runID
        self.sourceID = sourceID
        self.url = url
        self.title = title
        self.company = company
        self.provenance = provenance
        self.discoveredAt = discoveredAt
    }
}
