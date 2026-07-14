import Foundation

public enum DocumentKind: String, Codable, Sendable {
    case pdf
    case html
    case jpeg
    case png
    case heic
}
public struct ExtractedPage: Codable, Equatable, Sendable {
    public enum Method: String, Codable, Sendable { case embeddedText, visionOCR, html }

    public let pageNumber: Int
    public let text: String
    public let method: Method
    public let characterCount: Int

    public init(pageNumber: Int, text: String, method: Method) {
        self.pageNumber = pageNumber
        self.text = text
        self.method = method
        characterCount = text.count
    }
}

public struct DocumentExtraction: Codable, Equatable, Sendable {
    public let pages: [ExtractedPage]
    public let warnings: [String]

    public init(pages: [ExtractedPage], warnings: [String] = []) {
        self.pages = pages
        self.warnings = warnings
    }

    public var combinedText: String {
        pages.map(\.text).joined(separator: "\n\n")
    }
}

public protocol DocumentTextExtractor: Sendable {
    func extract(from url: URL, kind: DocumentKind) async throws -> DocumentExtraction
}

public protocol DocumentLibraryService: Sendable {
    func validate(url: URL) async throws -> ValidatedDocument
}

public struct ValidatedDocument: Hashable, Sendable {
    public let url: URL
    public let kind: DocumentKind
    public let byteCount: Int64

    public init(url: URL, kind: DocumentKind, byteCount: Int64) {
        self.url = url
        self.kind = kind
        self.byteCount = byteCount
    }
}

public enum DocumentError: Error, Equatable, Sendable {
    case unsupportedType
    case invalidSignature
    case invalidPDF
    case symbolicLinkRejected
    case notARegularFile
    case tooLarge(limit: Int64)
    case extractionFailed
}
