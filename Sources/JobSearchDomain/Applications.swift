import Foundation

public enum PackageOutputMode: String, Codable, CaseIterable, Sendable {
    case individual
    case merged
    case individualAndMerged
}

public enum PackageStatus: String, Codable, Sendable {
    case draft
    case building
    case complete
    case failed
}

public struct ApplicationPackage: Codable, Hashable, Sendable, Identifiable {
    public var id: ApplicationPackageID
    public var jobID: JobID
    public var status: PackageStatus
    public var outputMode: PackageOutputMode
    public var outputFolderName: String?
    public var createdAt: Date
    public var completedAt: Date?

    public init(
        id: ApplicationPackageID = .init(), jobID: JobID,
        status: PackageStatus = .draft, outputMode: PackageOutputMode = .individual,
        outputFolderName: String? = nil, createdAt: Date = .now, completedAt: Date? = nil
    ) {
        self.id = id
        self.jobID = jobID
        self.status = status
        self.outputMode = outputMode
        self.outputFolderName = outputFolderName
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}

public enum PackageItemKind: String, Codable, Sendable { case sourceDocument, generatedDraft }

public struct ApplicationPackageItem: Codable, Hashable, Sendable, Identifiable {
    public var id: ApplicationPackageItemID
    public var packageID: ApplicationPackageID
    public var kind: PackageItemKind
    public var documentID: DocumentID?
    public var draftID: GeneratedDraftID?
    public var filename: String
    public var sortOrder: Int
    public var isIncluded: Bool

    public init(
        id: ApplicationPackageItemID = .init(), packageID: ApplicationPackageID,
        kind: PackageItemKind, documentID: DocumentID? = nil,
        draftID: GeneratedDraftID? = nil, filename: String, sortOrder: Int,
        isIncluded: Bool = true
    ) {
        self.id = id
        self.packageID = packageID
        self.kind = kind
        self.documentID = documentID
        self.draftID = draftID
        self.filename = filename
        self.sortOrder = sortOrder
        self.isIncluded = isIncluded
    }
}

public enum GeneratedDraftKind: String, Codable, Sendable { case coverLetter, motivationLetter }

public struct GeneratedDraft: Codable, Hashable, Sendable, Identifiable {
    public var id: GeneratedDraftID
    public var packageID: ApplicationPackageID
    public var kind: GeneratedDraftKind
    public var content: String
    public var model: String
    public var promptVersion: String
    public var tokenUsage: TokenUsage
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: GeneratedDraftID = .init(), packageID: ApplicationPackageID,
        kind: GeneratedDraftKind, content: String, model: String,
        promptVersion: String, tokenUsage: TokenUsage = .init(),
        createdAt: Date = .now, updatedAt: Date = .now
    ) {
        self.id = id
        self.packageID = packageID
        self.kind = kind
        self.content = content
        self.model = model
        self.promptVersion = promptVersion
        self.tokenUsage = tokenUsage
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
