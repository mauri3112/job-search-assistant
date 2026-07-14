import Foundation

public enum DocumentKind: String, Codable, CaseIterable, Sendable {
    case curriculumVitae
    case recommendation
    case certificate
    case portfolio
    case supportingDocument
    case other
}

public enum DocumentContentType: String, Codable, Sendable {
    case pdf
    case html
    case jpeg
    case png
    case heic
}

public enum ExtractionStatus: String, Codable, Sendable {
    case pending
    case extracting
    case complete
    case failed
}

public struct Document: Codable, Hashable, Sendable, Identifiable {
    public var id: DocumentID
    public var displayName: String
    public var storedFilename: String
    public var contentType: DocumentContentType
    public var kind: DocumentKind
    public var sha256: String
    public var byteCount: Int64
    public var isEnabled: Bool
    public var isPrimary: Bool
    public var extractionStatus: ExtractionStatus
    public var extractionError: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: DocumentID = .init(), displayName: String, storedFilename: String,
        contentType: DocumentContentType, kind: DocumentKind, sha256: String,
        byteCount: Int64, isEnabled: Bool = true, isPrimary: Bool = false,
        extractionStatus: ExtractionStatus = .pending, extractionError: String? = nil,
        createdAt: Date = .now, updatedAt: Date = .now
    ) {
        self.id = id
        self.displayName = displayName
        self.storedFilename = storedFilename
        self.contentType = contentType
        self.kind = kind
        self.sha256 = sha256
        self.byteCount = byteCount
        self.isEnabled = isEnabled
        self.isPrimary = isPrimary
        self.extractionStatus = extractionStatus
        self.extractionError = extractionError
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

public struct DocumentPage: Codable, Hashable, Sendable, Identifiable {
    public var id: DocumentPageID
    public var documentID: DocumentID
    public var pageNumber: Int
    public var text: String
    public var usedOCR: Bool
    public var confidence: Double?

    public init(
        id: DocumentPageID = .init(), documentID: DocumentID, pageNumber: Int,
        text: String, usedOCR: Bool = false, confidence: Double? = nil
    ) {
        self.id = id
        self.documentID = documentID
        self.pageNumber = pageNumber
        self.text = text
        self.usedOCR = usedOCR
        self.confidence = confidence.map { min(1, max(0, $0)) }
    }
}

public struct ProfileEvidence: Codable, Hashable, Sendable, Identifiable {
    public var id: ProfileEvidenceID
    public var documentID: DocumentID?
    public var pageNumber: Int?
    public var excerpt: String
    public var createdAt: Date

    public init(
        id: ProfileEvidenceID = .init(), documentID: DocumentID? = nil,
        pageNumber: Int? = nil, excerpt: String, createdAt: Date = .now
    ) {
        self.id = id
        self.documentID = documentID
        self.pageNumber = pageNumber
        self.excerpt = excerpt
        self.createdAt = createdAt
    }
}
