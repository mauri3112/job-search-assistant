import Foundation

enum AppDestination: String, CaseIterable, Identifiable, Sendable {
    case profile = "Profile"
    case jobSearch = "Job Search"
    case settings = "Settings"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .profile: "person.text.rectangle"
        case .jobSearch: "briefcase"
        case .settings: "gearshape"
        }
    }
}
enum DocumentKind: String, CaseIterable, Sendable {
    case cv = "CV"
    case supporting = "Supporting document"
    case photo = "Photo"

    var systemImage: String {
        switch self {
        case .cv: "doc.text"
        case .supporting: "doc.badge.checkmark"
        case .photo: "person.crop.square"
        }
    }
}

struct ProfileDocument: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var kind: DocumentKind
    var detail: String
    var isEnabled: Bool
    var isPrimary: Bool
    var tags: [String]

    init(
        id: UUID = UUID(),
        name: String,
        kind: DocumentKind,
        detail: String,
        isEnabled: Bool = true,
        isPrimary: Bool = false,
        tags: [String] = []
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.detail = detail
        self.isEnabled = isEnabled
        self.isPrimary = isPrimary
        self.tags = tags
    }
}

enum ProfileFieldAuthority: String, Sendable {
    case userCorrection = "User correction"
    case userConfirmed = "Confirmed"
    case extracted = "Extracted"
    case inferred = "AI inference"

    var systemImage: String {
        switch self {
        case .userCorrection: "pencil.circle.fill"
        case .userConfirmed: "checkmark.seal.fill"
        case .extracted: "doc.text.magnifyingglass"
        case .inferred: "sparkles"
        }
    }
}

struct ProfileField: Identifiable, Hashable, Sendable {
    let id: UUID
    var label: String
    var value: String
    var authority: ProfileFieldAuthority
    var confidence: Double
    var evidence: String

    init(
        id: UUID = UUID(),
        label: String,
        value: String,
        authority: ProfileFieldAuthority,
        confidence: Double,
        evidence: String
    ) {
        self.id = id
        self.label = label
        self.value = value
        self.authority = authority
        self.confidence = confidence
        self.evidence = evidence
    }
}

struct ProfilePatch: Identifiable, Hashable, Sendable {
    let id: UUID
    let fieldID: UUID
    var fieldName: String
    var previousValue: String
    var proposedValue: String
    var evidence: String
    var isSelected: Bool
    var conflictsWithConfirmedValue: Bool

    init(
        id: UUID = UUID(),
        fieldID: UUID,
        fieldName: String,
        previousValue: String,
        proposedValue: String,
        evidence: String,
        isSelected: Bool,
        conflictsWithConfirmedValue: Bool = false
    ) {
        self.id = id
        self.fieldID = fieldID
        self.fieldName = fieldName
        self.previousValue = previousValue
        self.proposedValue = proposedValue
        self.evidence = evidence
        self.isSelected = isSelected
        self.conflictsWithConfirmedValue = conflictsWithConfirmedValue
    }
}

struct ProfileVersion: Identifiable, Hashable, Sendable {
    let id: UUID
    let version: Int
    let createdAt: Date
    let summary: String
    let source: String

    init(id: UUID = UUID(), version: Int, createdAt: Date = .now, summary: String, source: String) {
        self.id = id
        self.version = version
        self.createdAt = createdAt
        self.summary = summary
        self.source = source
    }
}

enum ChatRole: Sendable {
    case user
    case assistant
}

struct ChatMessage: Identifiable, Hashable, Sendable {
    let id: UUID
    let role: ChatRole
    let text: String
    let createdAt: Date

    init(id: UUID = UUID(), role: ChatRole, text: String, createdAt: Date = .now) {
        self.id = id
        self.role = role
        self.text = text
        self.createdAt = createdAt
    }
}

enum ProfileScanEvent: Sendable {
    case stage(String, progress: Double)
    case warning(String)
    case proposals([ProfilePatch])
}

enum JobStatus: String, CaseIterable, Sendable {
    case new = "New"
    case reviewing = "Reviewing"
    case applied = "Applied"
    case archived = "Archived"
}

struct FitDimension: Identifiable, Hashable, Sendable {
    let id: UUID
    let name: String
    let score: Int?
    let weight: Int
    let explanation: String
    let isDealBreaker: Bool

    init(
        id: UUID = UUID(),
        name: String,
        score: Int?,
        weight: Int,
        explanation: String,
        isDealBreaker: Bool = false
    ) {
        self.id = id
        self.name = name
        self.score = score
        self.weight = weight
        self.explanation = explanation
        self.isDealBreaker = isDealBreaker
    }
}

struct JobListing: Identifiable, Hashable, Sendable {
    let id: UUID
    var title: String
    var company: String
    var location: String
    var source: String
    var publishedAt: Date
    var fitScore: Int
    var status: JobStatus
    var isFavorite: Bool
    var summary: String
    var notes: String
    var dimensions: [FitDimension]
    var requirements: [ApplicationRequirement]

    init(
        id: UUID = UUID(),
        title: String,
        company: String,
        location: String,
        source: String,
        publishedAt: Date,
        fitScore: Int,
        status: JobStatus = .new,
        isFavorite: Bool = false,
        summary: String,
        notes: String = "",
        dimensions: [FitDimension],
        requirements: [ApplicationRequirement]
    ) {
        self.id = id
        self.title = title
        self.company = company
        self.location = location
        self.source = source
        self.publishedAt = publishedAt
        self.fitScore = fitScore
        self.status = status
        self.isFavorite = isFavorite
        self.summary = summary
        self.notes = notes
        self.dimensions = dimensions
        self.requirements = requirements
    }
}

struct JobSearchFilters: Equatable, Sendable {
    var query = ""
    var minimumFit = 0
    var status: JobStatus?
    var favoritesOnly = false
}

struct SearchSource: Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var address: String
    var isEnabled: Bool

    init(id: UUID = UUID(), name: String, address: String, isEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.address = address
        self.isEnabled = isEnabled
    }
}

struct SearchRun: Identifiable, Hashable, Sendable {
    let id: UUID
    let startedAt: Date
    var completedAt: Date?
    var foundCount: Int
    var analyzedCount: Int
    var warningCount: Int
    var state: String

    init(
        id: UUID = UUID(),
        startedAt: Date = .now,
        completedAt: Date? = nil,
        foundCount: Int = 0,
        analyzedCount: Int = 0,
        warningCount: Int = 0,
        state: String
    ) {
        self.id = id
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.foundCount = foundCount
        self.analyzedCount = analyzedCount
        self.warningCount = warningCount
        self.state = state
    }
}

enum JobSearchEvent: Sendable {
    case stage(String, progress: Double)
    case warning(String)
    case listing(JobListing)
    case completed(found: Int, analyzed: Int)
}

struct ApplicationRequirement: Identifiable, Hashable, Sendable {
    let id: UUID
    var title: String
    var detail: String
    var isRequired: Bool
    var isSatisfied: Bool

    init(
        id: UUID = UUID(),
        title: String,
        detail: String,
        isRequired: Bool = true,
        isSatisfied: Bool = false
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.isRequired = isRequired
        self.isSatisfied = isSatisfied
    }
}

enum ApplicationOutputMode: String, CaseIterable, Identifiable, Sendable {
    case individual = "Individual PDFs"
    case merged = "Merged PDF"
    case both = "Both"

    var id: String { rawValue }
}

struct ApplicationDocumentItem: Identifiable, Hashable, Sendable {
    let id: UUID
    var documentID: UUID?
    var name: String
    var filename: String
    var kind: DocumentKind
    var isIncluded: Bool

    init(
        id: UUID = UUID(),
        documentID: UUID? = nil,
        name: String,
        filename: String,
        kind: DocumentKind,
        isIncluded: Bool = true
    ) {
        self.id = id
        self.documentID = documentID
        self.name = name
        self.filename = filename
        self.kind = kind
        self.isIncluded = isIncluded
    }
}

struct ApplicationDraft: Identifiable, Hashable, Sendable {
    let id: UUID
    var title: String
    var body: String
    var isGenerated: Bool

    init(id: UUID = UUID(), title: String, body: String = "", isGenerated: Bool = false) {
        self.id = id
        self.title = title
        self.body = body
        self.isGenerated = isGenerated
    }
}

struct PreparationDraft: Identifiable, Sendable {
    let id: UUID
    let jobID: UUID
    var requirements: [ApplicationRequirement]
    var documents: [ApplicationDocumentItem]
    var drafts: [ApplicationDraft]
    var outputMode: ApplicationOutputMode
    var folderName: String
    var outputLocation: String

    init(
        id: UUID = UUID(),
        jobID: UUID,
        requirements: [ApplicationRequirement],
        documents: [ApplicationDocumentItem],
        drafts: [ApplicationDraft],
        outputMode: ApplicationOutputMode = .both,
        folderName: String,
        outputLocation: String
    ) {
        self.id = id
        self.jobID = jobID
        self.requirements = requirements
        self.documents = documents
        self.drafts = drafts
        self.outputMode = outputMode
        self.folderName = folderName
        self.outputLocation = outputLocation
    }
}

struct ApplicationBuildEvent: Sendable {
    let stage: String
    let progress: Double
    let completedLocation: String?
}

enum ConnectionState: Equatable, Sendable {
    case notTested
    case testing
    case connected
    case failed(String)
}

enum ModelRefreshState: Equatable, Sendable {
    case idle
    case refreshing
    case refreshed(Int)
    case failed(String)
}

enum SchedulingRegistrationState: Equatable, Sendable {
    case checking
    case registering
    case enabled
    case notRegistered
    case requiresApproval
    case unavailable(String)
    case failed(String)

    var isBusy: Bool {
        self == .checking || self == .registering
    }
}

struct ConnectionProbeSummary: Equatable, Sendable {
    let model: String
    let availableModelCount: Int
    let inputTokens: Int
    let outputTokens: Int
}

enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"

    var id: String { rawValue }
}
