import Foundation

public struct SearchPlan: Codable, Sendable, Equatable {
    public var queries: [String]
    public var targetTitles: [String]
    public var locations: [String]
    public var excludedTerms: [String]
    public var maximumResults: Int

    public init(
        queries: [String],
        targetTitles: [String] = [],
        locations: [String] = [],
        excludedTerms: [String] = [],
        maximumResults: Int = 50
    ) {
        self.queries = queries
        self.targetTitles = targetTitles
        self.locations = locations
        self.excludedTerms = excludedTerms
        self.maximumResults = max(1, maximumResults)
    }
}

public struct DiscoveryCandidate: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var url: URL
    public var probableTitle: String?
    public var probableCompany: String?
    public var probableLocation: String?
    public var query: String?
    public var source: String
    public var snippet: String?

    public init(
        id: UUID = UUID(),
        url: URL,
        probableTitle: String? = nil,
        probableCompany: String? = nil,
        probableLocation: String? = nil,
        query: String? = nil,
        source: String,
        snippet: String? = nil
    ) {
        self.id = id
        self.url = url
        self.probableTitle = probableTitle
        self.probableCompany = probableCompany
        self.probableLocation = probableLocation
        self.query = query
        self.source = source
        self.snippet = snippet
    }
}

public struct JobPage: Sendable, Equatable {
    public var requestedURL: URL
    public var finalURL: URL
    public var html: String
    public var fetchedAt: Date

    public init(requestedURL: URL, finalURL: URL, html: String, fetchedAt: Date = Date()) {
        self.requestedURL = requestedURL
        self.finalURL = finalURL
        self.html = html
        self.fetchedAt = fetchedAt
    }
}

public struct ExtractedJob: Codable, Sendable, Equatable {
    public var canonicalURL: URL
    public var title: String?
    public var company: String?
    public var location: String?
    public var descriptionText: String
    public var datePosted: String?
    public var deadline: String?
    public var employmentType: String?
    public var salaryText: String?
    public var applicationURL: URL?
    public var externalJobID: String?
    public var appearsToBeJob: Bool

    public init(
        canonicalURL: URL,
        title: String? = nil,
        company: String? = nil,
        location: String? = nil,
        descriptionText: String,
        datePosted: String? = nil,
        deadline: String? = nil,
        employmentType: String? = nil,
        salaryText: String? = nil,
        applicationURL: URL? = nil,
        externalJobID: String? = nil,
        appearsToBeJob: Bool
    ) {
        self.canonicalURL = canonicalURL
        self.title = title
        self.company = company
        self.location = location
        self.descriptionText = descriptionText
        self.datePosted = datePosted
        self.deadline = deadline
        self.employmentType = employmentType
        self.salaryText = salaryText
        self.applicationURL = applicationURL
        self.externalJobID = externalJobID
        self.appearsToBeJob = appearsToBeJob
    }
}

public protocol JobDiscoveryProvider: Sendable {
    var name: String { get }
    func discover(using plan: SearchPlan) async throws -> [DiscoveryCandidate]
}

public protocol JobPageFetcher: Sendable {
    func fetch(_ url: URL) async throws -> JobPage
}

public protocol JobPageExtractor: Sendable {
    func extract(from page: JobPage) throws -> ExtractedJob
}

public protocol JobAnalyzer: Sendable {
    associatedtype Analysis: Sendable
    func analyze(_ job: ExtractedJob) async throws -> Analysis
}

public enum DiscoveryError: Error, Sendable, Equatable, LocalizedError {
    case invalidURL
    case insecureURL
    case blockedHost(String)
    case tooManyRedirects
    case responseTooLarge
    case unsupportedContentType(String?)
    case invalidResponse(Int)
    case notAJob
    case extractionFailed(String)
    case runAlreadyActive

    public var errorDescription: String? {
        switch self {
        case .invalidURL: "The source URL is invalid."
        case .insecureURL: "Only public HTTPS sources are supported."
        case .blockedHost(let host): "The source resolves to a blocked host: \(host)."
        case .tooManyRedirects: "The source redirected too many times."
        case .responseTooLarge: "The job page exceeded the download limit."
        case .unsupportedContentType(let type): "Unsupported job-page content type: \(type ?? "unknown")."
        case .invalidResponse(let status): "The job page returned HTTP status \(status)."
        case .notAJob: "The page does not appear to be a job listing."
        case .extractionFailed(let message): message
        case .runAlreadyActive: "A job search is already running."
        }
    }
}

