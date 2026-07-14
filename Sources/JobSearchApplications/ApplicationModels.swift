import Foundation

public enum ApplicationOutputMode: String, Codable, Sendable {
    case individual
    case merged
    case individualAndMerged
}

public enum ApplicationDocumentRole: String, Codable, Sendable {
    case coverLetter
    case curriculumVitae
    case certificate
    case recommendation
    case supportingDocument
}

public struct ApplicationDocument: Hashable, Sendable {
    public let id: UUID
    public let role: ApplicationDocumentRole
    public let sourceURL: URL
    public let outputFilename: String

    public init(
        id: UUID = UUID(),
        role: ApplicationDocumentRole,
        sourceURL: URL,
        outputFilename: String
    ) {
        self.id = id
        self.role = role
        self.sourceURL = sourceURL
        self.outputFilename = outputFilename
    }
}

public struct ApplicationPackageRequest: Sendable {
    public let company: String
    public let role: String
    public let outputParent: URL
    public let documents: [ApplicationDocument]
    public let outputMode: ApplicationOutputMode
    public let mergedFilename: String

    public init(
        company: String,
        role: String,
        outputParent: URL,
        documents: [ApplicationDocument],
        outputMode: ApplicationOutputMode,
        mergedFilename: String = "Application.pdf"
    ) {
        self.company = company
        self.role = role
        self.outputParent = outputParent
        self.documents = documents
        self.outputMode = outputMode
        self.mergedFilename = mergedFilename
    }
}

public struct ApplicationPackageResult: Hashable, Sendable {
    public let folderURL: URL
    public let files: [URL]
    public let mergedPDF: URL?

    public init(folderURL: URL, files: [URL], mergedPDF: URL?) {
        self.folderURL = folderURL
        self.files = files
        self.mergedPDF = mergedPDF
    }
}

public protocol ApplicationPreparationService: Sendable {
    func validate(_ request: ApplicationPackageRequest) async throws
}

public protocol ApplicationPackageBuilder: Sendable {
    func build(_ request: ApplicationPackageRequest) async throws -> ApplicationPackageResult
}

public enum ApplicationPackageError: Error, Equatable, Sendable {
    case noDocuments
    case duplicateFilename(String)
    case missingSource(String)
    case sourceIsNotPDF(String)
    case emptyPDF(String)
    case outputAlreadyExists
    case outputConflictsWithInput
    case invalidMergedOutput
    case unableToAllocateFolder
}
