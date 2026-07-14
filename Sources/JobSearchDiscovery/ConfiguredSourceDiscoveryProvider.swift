import Foundation

public enum JobSourceType: String, Codable, Sendable, CaseIterable {
    case autoDetect
    case companyCareerPage
    case jobBoard
    case searchResultURL
    case directJobListing
}

public struct ConfiguredJobSource: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var url: URL
    public var type: JobSourceType
    public var enabled: Bool
    public var maximumLinks: Int

    public init(
        id: UUID = UUID(),
        name: String,
        url: URL,
        type: JobSourceType = .autoDetect,
        enabled: Bool = true,
        maximumLinks: Int = 100
    ) {
        self.id = id
        self.name = name
        self.url = url
        self.type = type
        self.enabled = enabled
        self.maximumLinks = max(1, maximumLinks)
    }
}

public struct ConfiguredSourceDiscoveryProvider: JobDiscoveryProvider, Sendable {
    public var name: String { source.name }
    private let source: ConfiguredJobSource
    private let fetcher: any JobPageFetcher
    private let linkDiscoverer: CareerPageLinkDiscoverer
    private let policy: PublicURLPolicy

    public init(
        source: ConfiguredJobSource,
        fetcher: any JobPageFetcher,
        linkDiscoverer: CareerPageLinkDiscoverer = CareerPageLinkDiscoverer()
    ) {
        self.source = source
        self.fetcher = fetcher
        self.linkDiscoverer = linkDiscoverer
        self.policy = PublicURLPolicy()
    }

    public func discover(using plan: SearchPlan) async throws -> [DiscoveryCandidate] {
        guard source.enabled else { return [] }
        try policy.validate(source.url)
        if source.type == .directJobListing {
            return [DiscoveryCandidate(url: source.url, source: source.name)]
        }
        let page = try await fetcher.fetch(source.url)
        let urls = try linkDiscoverer.discoverLinks(
            in: page.html, baseURL: page.finalURL, limit: min(source.maximumLinks, plan.maximumResults)
        )
        return urls.map { DiscoveryCandidate(url: $0, source: source.name) }
    }
}

