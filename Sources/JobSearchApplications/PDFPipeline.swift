import Foundation
@preconcurrency import PDFKit

public struct PDFMergeResult: Equatable, Sendable {
    public let outputURL: URL
    public let sourcePageCounts: [Int]
    public let outputPageCount: Int

    public init(outputURL: URL, sourcePageCounts: [Int], outputPageCount: Int) {
        self.outputURL = outputURL
        self.sourcePageCounts = sourcePageCounts
        self.outputPageCount = outputPageCount
    }
}

public actor OrderedPDFMerger {
    public init() {}

    public func merge(_ orderedSources: [URL], to outputURL: URL) throws -> PDFMergeResult {
        guard !orderedSources.isEmpty else { throw ApplicationPackageError.noDocuments }
        let normalizedOutput = outputURL.standardizedFileURL.resolvingSymlinksInPath()
        guard
            !orderedSources.contains(where: {
                $0.standardizedFileURL.resolvingSymlinksInPath() == normalizedOutput
            })
        else { throw ApplicationPackageError.outputConflictsWithInput }
        guard !FileManager.default.fileExists(atPath: outputURL.path) else {
            throw ApplicationPackageError.outputAlreadyExists
        }
        let merged = PDFDocument()
        var pageCounts: [Int] = []
        for source in orderedSources {
            guard source.pathExtension.lowercased() == "pdf", let sourceDocument = PDFDocument(url: source) else {
                throw ApplicationPackageError.sourceIsNotPDF(source.lastPathComponent)
            }
            guard sourceDocument.pageCount > 0 else {
                throw ApplicationPackageError.emptyPDF(source.lastPathComponent)
            }
            pageCounts.append(sourceDocument.pageCount)
            for pageIndex in 0..<sourceDocument.pageCount {
                guard let page = sourceDocument.page(at: pageIndex) else {
                    throw ApplicationPackageError.invalidMergedOutput
                }
                merged.insert(page, at: merged.pageCount)
            }
        }
        let expectedPages = pageCounts.reduce(0, +)
        guard merged.pageCount == expectedPages, let data = merged.dataRepresentation() else {
            throw ApplicationPackageError.invalidMergedOutput
        }

        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let staging = outputURL.deletingLastPathComponent()
            .appendingPathComponent(".\(UUID().uuidString).pdf-staging")
        do {
            try data.write(to: staging, options: [.atomic])
            guard let validation = PDFDocument(url: staging), validation.pageCount == expectedPages else {
                throw ApplicationPackageError.invalidMergedOutput
            }
            try fileManager.moveItem(at: staging, to: outputURL)
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
        return PDFMergeResult(
            outputURL: outputURL,
            sourcePageCounts: pageCounts,
            outputPageCount: expectedPages
        )
    }
}
