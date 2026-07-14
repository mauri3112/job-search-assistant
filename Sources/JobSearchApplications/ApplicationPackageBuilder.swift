import AppKit
import Darwin
import Foundation
import JobSearchPlatform

public struct DefaultApplicationPreparationService: ApplicationPreparationService {
    public init() {}

    public func validate(_ request: ApplicationPackageRequest) async throws {
        guard !request.documents.isEmpty else { throw ApplicationPackageError.noDocuments }
        var names = Set<String>()
        for document in request.documents {
            let name = Self.pdfFilename(document.outputFilename, fallback: "document.pdf")
            let key = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            guard names.insert(key).inserted else {
                throw ApplicationPackageError.duplicateFilename(name)
            }
        }
        for document in request.documents {
            guard FileManager.default.fileExists(atPath: document.sourceURL.path) else {
                throw ApplicationPackageError.missingSource(document.sourceURL.lastPathComponent)
            }
            guard document.sourceURL.pathExtension.lowercased() == "pdf" else {
                throw ApplicationPackageError.sourceIsNotPDF(document.sourceURL.lastPathComponent)
            }
        }
    }

    fileprivate static func pdfFilename(_ value: String, fallback: String) -> String {
        let sanitized = FilenameSanitizer.sanitize(value, fallback: fallback)
        return sanitized.lowercased().hasSuffix(".pdf") ? sanitized : sanitized + ".pdf"
    }
}

public actor AtomicApplicationPackageBuilder: ApplicationPackageBuilder {
    private let validator: any ApplicationPreparationService
    private let merger: OrderedPDFMerger

    public init(
        validator: any ApplicationPreparationService = DefaultApplicationPreparationService(),
        merger: OrderedPDFMerger = OrderedPDFMerger()
    ) {
        self.validator = validator
        self.merger = merger
    }

    public func build(_ request: ApplicationPackageRequest) async throws -> ApplicationPackageResult {
        try await validator.validate(request)
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: request.outputParent, withIntermediateDirectories: true)
        let base = FilenameSanitizer.sanitize("\(request.company) - \(request.role)", fallback: "Application")
        let staging = request.outputParent.appendingPathComponent(".\(UUID().uuidString).package", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
        var copied: [URL] = []
        var mergedURL: URL?
        let finalURL: URL
        do {
            if request.outputMode == .individual || request.outputMode == .individualAndMerged {
                for document in request.documents {
                    let filename = DefaultApplicationPreparationService.pdfFilename(
                        document.outputFilename,
                        fallback: "document.pdf"
                    )
                    let destination = staging.appendingPathComponent(filename)
                    try fileManager.copyItem(at: document.sourceURL, to: destination)
                    copied.append(destination)
                }
            }
            if request.outputMode == .merged || request.outputMode == .individualAndMerged {
                let name = DefaultApplicationPreparationService.pdfFilename(
                    request.mergedFilename,
                    fallback: "Application.pdf"
                )
                let destination = staging.appendingPathComponent(name)
                _ = try await merger.merge(request.documents.map(\.sourceURL), to: destination)
                mergedURL = destination
            }
            // An exclusive rename makes the completed directory visible in one operation and never overwrites.
            finalURL = try UniqueFolderAllocator.promote(
                staging: staging,
                parent: request.outputParent,
                baseName: base
            )
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }

        let finalFiles = copied.map { finalURL.appendingPathComponent($0.lastPathComponent) }
        let finalMerged = mergedURL.map { finalURL.appendingPathComponent($0.lastPathComponent) }
        return ApplicationPackageResult(folderURL: finalURL, files: finalFiles, mergedPDF: finalMerged)
    }
}

public enum UniqueFolderAllocator {
    public static func allocate(parent: URL, baseName: String, maximumAttempts: Int = 10_000) throws -> URL {
        for index in 0..<maximumAttempts {
            let name = index == 0 ? baseName : "\(baseName) (\(index + 1))"
            let candidate = parent.appendingPathComponent(name, isDirectory: true)
            if Darwin.mkdir(candidate.path, S_IRWXU) == 0 { return candidate }
            if errno != EEXIST { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
        throw ApplicationPackageError.unableToAllocateFolder
    }

    public static func promote(
        staging: URL,
        parent: URL,
        baseName: String,
        maximumAttempts: Int = 10_000
    ) throws -> URL {
        for index in 0..<maximumAttempts {
            let name = index == 0 ? baseName : "\(baseName) (\(index + 1))"
            let candidate = parent.appendingPathComponent(name, isDirectory: true)
            if Darwin.renamex_np(staging.path, candidate.path, UInt32(RENAME_EXCL)) == 0 {
                return candidate
            }
            if errno != EEXIST { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        }
        throw ApplicationPackageError.unableToAllocateFolder
    }
}

@MainActor
public protocol FinderRevealing: Sendable {
    func reveal(_ urls: [URL])
}

@MainActor
public struct WorkspaceFinderRevealer: FinderRevealing {
    public init() {}

    public func reveal(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
